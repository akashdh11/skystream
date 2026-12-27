import 'dart:async';

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_client.dart';
import '../client/mpv_error.dart';
import '../client/mpv_event.dart';
import '../ffi/win32_window.dart';
import '../sky_player_mpv.dart' show MpvTitleBar;
import 'window_place.dart';

/// What draws mpv's window. The engine says it: on Linux it depends on the
/// machine and on the options mpv starts with.
enum MpvWindowSystem { windows, x11, wayland, macos }

/// mpv's window: what the app wants of it, what mpv says of it, and the way from
/// one to the other.
///
/// It lives as long as the engine. mpv can be lost and started again under it,
/// so it is given each one with [attach], and remembers in between what the
/// window should be like.
///
/// The engine calls [comeWithPicture] before it loads a film. Then mpv brings the
/// window up with the first picture, so a source that is dead never shows one.
/// When the film begins to play the engine calls [show], for sound without a
/// picture. From then on the window stays, also between two films, until [hide].
///
/// No call waits longer than five seconds, and [endWaits] ends the waiting
/// sooner. Nothing here ever fails.
final class MpvWindow implements EngineWindow {
  /// A film without a title has [appName] on its window.
  ///
  /// [stopPlaying] has mpv leave the film, since its window goes. When that went
  /// by itself while mpv lives on, [failPlaying] is called before: what was open
  /// has failed, and has to say so by the time the app hears of the loss.
  ///
  /// [letGo] is called right before mpv takes the pointer to drag the window: mpv
  /// then lets go of the mouse button by itself, and that must not count as a
  /// click. [win32] is for tests, and only [MpvWindowSystem.windows] has one.
  /// [onX11Window] is that of the engine's config.
  MpvWindow({
    required this.system,
    required this._appName,
    required this._stopPlaying,
    required this._failPlaying,
    required this._letGo,
    this._titleBar = MpvTitleBar.none,
    this._windowsIconResource = 101,
    this._windowsEdge,
    this._onX11Window,
    Win32Window? win32,
  }) : _win32 = system == MpvWindowSystem.windows
           ? win32 ?? Win32Window()
           : null;

  static const _longestWait = Duration(seconds: 5);

  final MpvWindowSystem system;
  final String _appName;
  final Future<void> Function() _stopPlaying;
  final void Function() _failPlaying;
  final void Function() _letGo;
  final MpvTitleBar _titleBar;
  final int _windowsIconResource;
  final int? _windowsEdge;
  final void Function(int window)? _onX11Window;
  final Win32Window? _win32;

  final _events = StreamController<EngineWindowEvent>.broadcast();
  bool _isDisposed = false;

  _Mpv? _mpv;
  _Wish _wish = _Wish.none;

  /// What the window should be like: its title, its place, and which of its
  /// states are on.
  String _title = '';
  WindowFrame? _frame;
  final _wanted = <_Trait>{};

  /// What of it mpv doesn't know yet. A new window is told everything: mpv keeps
  /// what the last one was.
  final _untold = {..._Trait.values};

  /// The states that are on as far as the app has heard.
  final _reported = <_Trait>{};

  /// Whether a window that was up has gone with its mpv, and the app wasn't told,
  /// since the next mpv is to bring it back.
  bool _isMissing = false;

  /// Whether the window should come to the front.
  bool _wantsFocus = false;

  /// The scale of the screen on Wayland, as mpv told it last.
  double _scale = 1;

  /// The calls that wait, and what wakes them: anything that happens here.
  final _waiting = <_Patience>{};
  var _change = Completer<void>();

  /// That of the newest [show].
  _Patience? _showing;

  @override
  Stream<EngineWindowEvent> get events => _events.stream;

  @override
  bool get isVisible => _mpv?.isShown ?? false;

  @override
  bool get isFullscreen => _is(_Trait.fullscreen);

  @override
  bool get isMaximized => _is(_Trait.maximized);

  /// On X11 it always is: without it the window couldn't be resized.
  @override
  bool get hasTitleBar => switch (system) {
    MpvWindowSystem.windows => _titleBar == MpvTitleBar.system,
    MpvWindowSystem.x11 || MpvWindowSystem.macos => true,
    MpvWindowSystem.wayland =>
      _mpv?.hasBorder ?? _titleBar == MpvTitleBar.system,
  };

  /// Takes the place of the mpv before, as after a [detach] that is silent.
  ///
  /// The engine must not observe these properties itself: `fullscreen`,
  /// `window-maximized`, `window-minimized`, `border`, `window-id` and
  /// `vo-configured`. Two more are listened to, which `MpvOsd` observes:
  /// `osd-dimensions` and `display-hidpi-scale`.
  void attach(MpvClient client) {
    detach(isSilent: true);
    if (_isDisposed || !client.isAlive) return;
    final mpv = _mpv = _Mpv(client);
    mpv.events = client.events.listen((event) => _onEvent(mpv, event));
    for (final _Trait(:property, :isState) in _Trait.values) {
      if (isState) client.observeProperty(property);
    }
    if (system == MpvWindowSystem.wayland) client.observeProperty('border');
    if (_win32 != null) client.observeProperty('window-id');
    client.observeProperty('vo-configured');
    _work();
  }

  /// mpv has gone, or hangs and is given up. The window goes with it, and the
  /// next one comes up as it was.
  ///
  /// [isSilent] is for an mpv that another one takes over from: the app hears
  /// nothing, and a window that was up comes back as soon as the next mpv is
  /// here. If none comes after all, call this once more: then the app hears it.
  void detach({bool isSilent = false}) {
    final mpv = _mpv;
    final wasUp = _isMissing || mpv != null && _hasWindow(mpv);
    if (mpv == null && !wasUp) return;
    final wish = wasUp ? _Wish.now : _wish;
    mpv?.letGo();
    _mpv = null;
    _drop(mpv);
    if (isSilent) {
      _wish = wish;
      _isMissing = wasUp;
    } else if (wasUp) {
      _events.add(const WindowLost());
    }
  }

  /// Takes the window off the screen where it can, and ends all that waits and
  /// the [events]. The engine ends mpv after it.
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    _drop(_mpv);
    detach();
    endWaits();
    unawaited(_events.close());
  }

  /// Ends every call that waits, since a newer one counts. What they asked for
  /// still happens.
  void endWaits() {
    for (final patience in _waiting) {
      patience.isOver = true;
    }
    _changed();
  }

  /// The viewer wants the window closed. mpv leaves it open, and so does this. One
  /// that is on its way out may still be there to click on.
  void reportCloseRequest() {
    if (_isThere) _events.add(const WindowCloseRequested());
  }

  @override
  Future<void> place({
    WindowFrame? frame,
    bool? fullscreen,
    bool? maximized,
    String? title,
  }) {
    if (title != null) {
      _title = title;
      _untold.add(_Trait.title);
    }
    if (maximized != null) _want(_Trait.maximized, maximized);
    if (fullscreen != null) _want(_Trait.fullscreen, fullscreen);
    if (frame != null && _isOnScreen(frame)) {
      _frame = frame;
      _untold.add(_Trait.place);
    }
    return _tellMpv();
  }

  /// Has the window come up with the first picture. It ends when mpv knows where
  /// and how, so load the film after it.
  Future<void> comeWithPicture() {
    if (_wish == _Wish.none) _wishFor(_Wish.withPicture);
    return _tellMpv();
  }

  /// It ends when the window is up and in its place, or when mpv has none to
  /// give. Without an mpv it ends at once, and the window comes with the next one.
  ///
  /// After five seconds it gives up, and a window that comes later goes again: by
  /// then nobody expects one. Unless a newer call still waits for it.
  @override
  Future<void> show() async {
    if (_isDisposed) return;
    _wishFor(_Wish.now);
    _work();
    await _patiently((patience) async {
      _showing = patience;
      await _until(patience, () {
        final mpv = _mpv;
        return _isAtRest &&
            (mpv == null || !_isWanted(mpv) || mpv.isSettled && !mpv.isCloaked);
      });
      final mpv = _mpv;
      if (patience.hasRunOut &&
          patience == _showing &&
          mpv != null &&
          !_hasWindow(mpv)) {
        _giveUp(mpv);
        _work();
      }
    });
  }

  /// The film that had the window [show] is over before it was up. Nobody expects
  /// it any more, unless it was up before and only has to come back.
  void callOff() {
    if (_wish != _Wish.now || _isMissing || _isThere) return;
    _drop(_mpv);
    _work();
  }

  @override
  Future<void> hide() async {
    if (_isDisposed) return;
    final mpv = _mpv;
    _drop(mpv);
    await _patiently((patience) => _stop(mpv, patience));
  }

  @override
  Future<void> focus() async {
    if (!_isThere || system == MpvWindowSystem.wayland) return;
    _wantsFocus = true;
    await _tellMpv();
  }

  @override
  Future<void> setFullscreen(bool fullscreen) =>
      _switch(_Trait.fullscreen, fullscreen);

  @override
  Future<void> setMaximized(bool maximized) =>
      _switch(_Trait.maximized, maximized);

  @override
  Future<void> minimize() async {
    if (_isThere) await _switch(_Trait.minimized, true);
  }

  @override
  Future<void> setStayOnTop(bool enabled) => _switch(_Trait.onTop, enabled);

  /// It goes to mpv at once: the button that is down now is what counts.
  @override
  Future<void> beginDrag() async {
    if (!_isThere) return;
    _letGo();
    unawaited(_answer(_mpv!.client.command(['begin-vo-dragging'])));
  }

  @override
  Future<WindowFrame?> frame() async {
    final mpv = _mpv;
    if (_win32 == null || mpv == null || !isVisible) return null;
    if (_wanted.contains(_Trait.minimized)) return null;
    _keepFrame(mpv);
    return _frame;
  }

  /// mpv's word on a window that is up. Of one that isn't, how it will come up.
  bool _is(_Trait state) {
    final mpv = _mpv;
    final states = mpv != null && _hasWindow(mpv) && mpv.isKnown
        ? mpv.said
        : _wanted;
    return states.contains(state);
  }

  /// Tells the app which states have changed since it heard of them.
  void _report() {
    if (_isDisposed) return;
    for (final state in _Trait.values) {
      final event = state.event;
      if (event == null) continue;
      final isOn = _is(state);
      if (isOn ? _reported.add(state) : _reported.remove(state)) {
        _events.add(event(isOn));
      }
    }
  }

  void _want(_Trait state, bool isOn) {
    if (_isDisposed) return;
    // Once it fills the screen, nobody may be able to say where it was before.
    if (_mpv case final mpv?) _keepFrame(mpv);
    isOn ? _wanted.add(state) : _wanted.remove(state);
    _untold.add(state);
  }

  Future<void> _switch(_Trait state, bool isOn) {
    _want(state, isOn);
    return _tellMpv();
  }

  /// A window that was hidden or lost comes up as it was, but never minimised.
  void _wishFor(_Wish wish) {
    if (_wish == _Wish.none) _wanted.remove(_Trait.minimized);
    _wish = wish;
  }

  /// Ends when mpv has been told everything. Without a window that would show it
  /// there is nothing to wait for: it is kept.
  Future<void> _tellMpv() {
    _report();
    _work();
    return _patiently((patience) => _until(patience, () => _isAtRest));
  }

  /// Whether the window is one the app wants, and not one on its way out.
  bool _isWanted(_Mpv mpv) => _wish != _Wish.none && !mpv.isGoing;

  bool _hasWindow(_Mpv mpv) => mpv.isUp && _isWanted(mpv);

  /// Whether there is a window that something can be done to.
  bool get _isThere {
    final mpv = _mpv;
    return mpv != null && _hasWindow(mpv);
  }

  /// Whether nothing is left to do for a window that is wanted.
  bool get _isAtRest {
    final mpv = _mpv;
    return mpv == null || _wish == _Wish.none || !mpv.isGoing && !mpv.isBusy;
  }

  /// From now on no window is wanted. The one there is goes, and so does one
  /// that is still coming. Who waits for it is done.
  void _drop(_Mpv? mpv) {
    if (mpv != null) _keepFrame(mpv);
    _wish = _Wish.none;
    _isMissing = false;
    _wantsFocus = false;
    _untold.addAll(_Trait.values);
    if (mpv != null && !mpv.isGoing) _dismiss(mpv);
    _report();
    _changed();
  }

  /// Windows takes the window off the screen at once. mpv may take its time, or
  /// never answer again.
  void _dismiss(_Mpv mpv) {
    mpv.isGoing = true;
    final handle = mpv.handle;
    if (handle == null) return;
    mpv.isTakenOff = true;
    _win32!.hide(handle);
  }

  /// Has the engine stop what plays, and ends when the window has gone.
  ///
  /// mpv first has to let go of the window. If the film stopped before that, the
  /// window would stay a moment without a picture, or come back.
  Future<void> _stop(_Mpv? mpv, _Patience patience) async {
    bool isThere() => mpv != null && mpv == _mpv;
    mpv?.stops++;
    _work();
    await _until(patience, () => !isThere() || !mpv!.isHeld && !mpv.isBusy);
    if (_isDisposed) return; // The engine ends mpv itself.
    var hasStopped = false;
    unawaited(
      Future.sync(_stopPlaying).whenComplete(() {
        hasStopped = true;
        mpv?.stops--;
        _work();
        _changed();
      }),
    );
    await _until(patience, () => hasStopped && (!isThere() || !mpv!.isGoing));
  }

  /// Goes on with what mpv has to do, unless it is at it. When nothing is left,
  /// all that waits looks again.
  void _work() {
    final mpv = _mpv;
    if (mpv != null && !mpv.isBusy) unawaited(_workOn(mpv));
  }

  /// One step after the other, since mpv may carry out two requests in either
  /// order. What comes next is decided only when it begins, so the last wish
  /// counts.
  Future<void> _workOn(_Mpv mpv) async {
    mpv.isBusy = true;
    try {
      while (mpv == _mpv && mpv.client.isAlive) {
        final step = _nextStep(mpv);
        if (step == null) break;
        await step;
      }
    } finally {
      mpv.isBusy = false;
      _changed();
    }
  }

  /// Begins the next step. Null when there is none. Each one changes what led to
  /// it, or this would never end.
  Future<void>? _nextStep(_Mpv mpv) {
    if (mpv.isGoing && mpv.hasGone) mpv.isGoing = false;
    // A window may leave out what changes along with its geometry.
    if (mpv.isMoving) return _windowIsThrough(mpv);
    if (!_isWanted(mpv)) return mpv.isHeld ? _release(mpv) : null;
    for (final trait in _Trait.values) {
      if (trait == _Trait.place && _hasToStay(mpv)) continue;
      if (_untold.remove(trait)) return _tell(mpv, trait);
    }
    if (!mpv.isHeld && (mpv.isUp || _wish == _Wish.now)) return _hold(mpv);
    if (!mpv.isKnown) return null;
    if (!mpv.isSettled) return _settle(mpv);
    if (mpv.isPlaceSet && mpv.isPlaceOld && !mpv.isMaximized) {
      return _forgetPlace(mpv);
    }
    if (mpv.isPlaceOwed && _moveIntoPlace(mpv)) {
      mpv
        ..isPlaceOwed = false
        ..isMoving = true;
      return _windowIsThrough(mpv);
    }
    if (_wantsFocus) return _bringForward(mpv);
    return null;
  }

  /// Whether a new place has to wait, since the window is minimised or fills the
  /// screen and is to stay so.
  ///
  /// Any geometry would end the maximised state, except on Wayland: w32_common.c
  /// and x11_common.c, `VOCTRL_VO_OPTS_CHANGED`. For a minimised window mpv's
  /// thread may wait on X11 until it is back: `wait_until_mapped`.
  bool _hasToStay(_Mpv mpv) =>
      system != MpvWindowSystem.wayland &&
      mpv.isUp &&
      mpv.said.any(_wanted.contains);

  /// Has mpv keep a window from now on, and open one if it has none.
  ///
  /// With `yes` it would open none while a film loads. If it can't open one, it
  /// takes the option back and tells nobody: playloop.c, `handle_force_window`.
  Future<void> _hold(_Mpv mpv) async {
    await _set(mpv, 'force-window', 'immediate');
    mpv.isHeld = await _get(mpv, 'force-window') == 'immediate';
    if (mpv.isHeld || mpv != _mpv) return;
    mpv.isUp ? _lose(mpv) : _giveUp(mpv);
  }

  /// No window comes. If there was one with the mpv before, it is lost now.
  void _giveUp(_Mpv mpv) => _isMissing ? _lose(mpv) : _drop(mpv);

  /// Lets mpv close its window: now if nothing plays, else when that ends.
  Future<void> _release(_Mpv mpv) async {
    await _set(mpv, 'force-window', 'no');
    mpv.isHeld = false;
  }

  Future<void> _tell(_Mpv mpv, _Trait trait) {
    if (trait.moves) {
      mpv
        ..isMoving = _win32 != null && mpv.isUp
        ..size = null; // That of before. mpv tells it anew if it changes.
    }
    return switch (trait) {
      _Trait.title => _set(mpv, trait.property, _titleForMpv),
      _Trait.place => _tellPlace(mpv),
      _ => _set(mpv, trait.property, _wanted.contains(trait)),
    };
  }

  /// Behind `$>` mpv leaves the text as it is. What would break the line becomes
  /// a space.
  String get _titleForMpv {
    final title = _title
        .replaceAll(RegExp(r'[\x00-\x1F\x7F-\x9F\u2028\u2029]+'), ' ')
        .trim();
    return '\$>${title.isEmpty ? _appName : title}';
  }

  Future<void> _tellPlace(_Mpv mpv) async {
    final frame = _frame;
    if (_win32 case final win32?) {
      final place = frame == null
          ? null
          : placeOnWindows(
              frame,
              monitors: win32.monitors(),
              border: _windowsBorder,
              fillsScreen:
                  _wanted.contains(_Trait.fullscreen) ||
                  _wanted.contains(_Trait.maximized),
            );
      mpv
        ..outer = place?.outer
        ..isPlaceOwed = false;
      if (mpv.isUp && _moveIntoPlace(mpv)) return;
      // mpv leaves a window that is up on its monitor, whatever it is told. So
      // that is put right once the window is a plain one.
      mpv.isPlaceOwed = mpv.isUp && place != null;
      await _set(mpv, 'screen', place?.screen ?? 'default');
      return _set(mpv, 'geometry', place?.geometry ?? '');
    }
    await _set(mpv, 'geometry', switch (system) {
      _ when frame == null => '',
      MpvWindowSystem.x11 => placeOnX11(frame, isUp: mpv.isUp),
      _ => sizeOnWayland(frame, _scale),
    });
    mpv.isPlaceSet = system == MpvWindowSystem.x11 && frame != null;
    _agePlace(mpv);
  }

  /// Puts a plain window on Windows exactly where it should be. False when that
  /// isn't possible: one in full screen has its place later.
  bool _moveIntoPlace(_Mpv mpv) {
    final _Mpv(:handle, :outer) = mpv;
    if (handle == null ||
        outer == null ||
        mpv.said.isNotEmpty ||
        _wanted.any((trait) => trait.isState)) {
      return false;
    }
    if (_win32!.frameOf(handle) != outer) _win32.place(handle, outer);
    return true;
  }

  /// Once for each new window: puts right what came out differently.
  Future<void> _settle(_Mpv mpv) async {
    mpv
      ..isSettled = true
      ..isMoving = _win32 != null;
    if (system == MpvWindowSystem.x11 && _onX11Window != null) {
      final window = await _get(mpv, 'window-id');
      if (window is int && _hasWindow(mpv)) _onX11Window(window);
    }
    if (_win32 == null) return;
    // mpv tells what changed together in any order, so the window's number may
    // still be on its way.
    if (mpv.handle == null) {
      final handle = await _get(mpv, 'window-id');
      if (!_hasWindow(mpv)) return;
      _onHandle(mpv, handle as int?);
    }
    _moveIntoPlace(mpv);
    // Windows gives a new window the keyboard only if the viewer's last key or
    // click went to this program.
    final hasKeyboard = await _windowIsThrough(mpv);
    if (!hasKeyboard && _hasWindow(mpv) && !mpv.isMinimized) _focus(mpv);
  }

  void _focus(_Mpv mpv) {
    if (mpv.handle case final handle?) _win32!.focus(handle);
  }

  /// Starts the second after which the window's place is an old one.
  ///
  /// On X11 mpv then has to forget it, or it would put the window back there with
  /// every film. Sooner the window manager may still be at work on it. On Wayland
  /// the size of the window is the viewer's from then on.
  void _agePlace(_Mpv mpv) {
    mpv.placeTimer?.cancel();
    mpv.isPlaceOld = false;
    if (!mpv.isUp || _win32 != null) return;
    mpv.placeTimer = Timer(const Duration(seconds: 1), () {
      mpv.isPlaceOld = true;
      _work();
    });
  }

  /// A maximised window has to wait: even an empty geometry makes it small.
  Future<void> _forgetPlace(_Mpv mpv) {
    mpv.isPlaceSet = false;
    return _set(mpv, 'geometry', '');
  }

  Future<void> _bringForward(_Mpv mpv) async {
    _wantsFocus = false;
    final isMinimized = _wanted.remove(_Trait.minimized);
    if (isMinimized) await _set(mpv, 'window-minimized', false);
    switch (system) {
      case MpvWindowSystem.windows:
        if (isMinimized) await _windowIsThrough(mpv);
        if (_hasWindow(mpv)) _focus(mpv);
      case MpvWindowSystem.x11 when isMinimized:
        break; // It has asked for the keyboard with that.
      case MpvWindowSystem.x11 when mpv.isMaximized && !mpv.isFullscreen:
        // A geometry would make it small.
        await _set(mpv, 'window-minimized', true);
        await _windowIsThrough(mpv);
        await _set(mpv, 'window-minimized', false);
      case MpvWindowSystem.x11:
        // With `all` mpv asks for the keyboard whenever it is told a geometry.
        await _set(mpv, 'focus-on', 'all');
        await _forgetPlace(mpv);
        await _windowIsThrough(mpv);
        await _set(mpv, 'focus-on', 'open');
      case MpvWindowSystem.wayland || MpvWindowSystem.macos:
        break;
    }
  }

  void _onEvent(_Mpv mpv, MpvEvent event) {
    switch (event) {
      case MpvSettled():
        // By now it has told all that came with a new window.
        if (!mpv.isUp || mpv.isKnown) return;
        mpv
          ..isKnown = true
          ..cameUpFull = mpv.isFullscreen;
        _Trait.values
            .where((trait) => trait.isState)
            .forEach((state) => _follow(mpv, state));
      case MpvPropertyChange(name: 'window-id', :final value):
        _onHandle(mpv, value is int ? value : null);
      case MpvPropertyChange(name: 'vo-configured', :final value):
        _onUp(mpv, value == true);
      case MpvPropertyChange(name: 'border', :final value):
        mpv.hasBorder = value is bool ? value : null;
      case MpvPropertyChange(name: 'display-hidpi-scale', :final num value)
          when system == MpvWindowSystem.wayland && value > 0:
        _onScale(mpv, value.toDouble());
      case MpvPropertyChange(
            name: 'osd-dimensions',
            value: {'w': final int width, 'h': final int height},
          )
          when width > 0 && height > 0:
        mpv.size = (width: width, height: height);
        return;
      case MpvPropertyChange(:final name, :final value):
        final state = _Trait.values
            .where((trait) => trait.isState && trait.property == name)
            .firstOrNull;
        if (state == null) return;
        value == true ? mpv.said.add(state) : mpv.said.remove(state);
        _follow(mpv, state);
      default:
        return;
    }
    _report();
    _work();
  }

  void _onHandle(_Mpv mpv, int? handle) {
    if (handle == mpv.handle) return;
    mpv.handle = handle;
    // The window may still count as up for a moment.
    if (handle == null) return;
    mpv.isTakenOff = false;
    _lookAtCloak(mpv);
    if (!_isWanted(mpv)) return _dismiss(mpv);
    _win32!.setIcon(handle, _windowsIconResource);
    if (_windowsEdge case final color?) _win32.setEdge(handle, color);
  }

  void _onUp(_Mpv mpv, bool isUp) {
    if (isUp == mpv.isUp) return;
    if (!isUp && mpv.isHeld && _isWanted(mpv)) _lose(mpv);
    mpv
      ..isUp = isUp
      ..isKnown = false
      ..isSettled = false
      ..isMoving = false
      ..isPlaceOwed = false;
    _agePlace(mpv);
    _lookAtCloak(mpv);
    if (!isUp) return;
    _isWanted(mpv) ? _isMissing = false : _dismiss(mpv);
  }

  /// Our mpv has a new window on Windows wait for its first picture, unseen and
  /// for 1.5 s at most: w32_common.c, `set_cloaked`. Until then the viewer sees
  /// the app. mpv doesn't say when that is over.
  void _lookAtCloak(_Mpv mpv) {
    mpv.cloakTimer?.cancel();
    final handle = mpv.handle;
    mpv.isCloaked =
        mpv.isUp && handle != null && (_win32?.isCloaked(handle) ?? false);
    if (!mpv.isCloaked) return _changed();
    mpv.cloakTimer = Timer(
      const Duration(milliseconds: 20),
      () => _lookAtCloak(mpv),
    );
  }

  /// mpv knows the scale only once it is on a screen, so the first window may
  /// come up too big. Once its place is old, the viewer has taken it to another
  /// screen.
  void _onScale(_Mpv mpv, double scale) {
    if (scale == _scale) return;
    _scale = scale;
    if (_frame != null && !mpv.isPlaceOld) _untold.add(_Trait.place);
  }

  /// What the viewer does to the window counts from now on, unless the app has
  /// asked for something that mpv wasn't told yet.
  void _follow(_Mpv mpv, _Trait state) {
    if (!mpv.isKnown || _untold.contains(state)) return;
    mpv.said.contains(state) ? _wanted.add(state) : _wanted.remove(state);
    if (mpv.cameUpFull && !mpv.isFullscreen) {
      mpv.cameUpFull = false;
      // GNOME takes the title bar's height off its size then. This tells it that
      // size again.
      if (system == MpvWindowSystem.x11 && _frame != null) {
        _untold.add(_Trait.place);
      }
    }
  }

  /// The window has gone by itself, and mpv lives on.
  void _lose(_Mpv mpv) {
    _drop(mpv);
    unawaited(_patiently((patience) => _stop(mpv, patience)));
    _failPlaying();
    _events.add(const WindowLost());
  }

  WindowsBorder get _windowsBorder => WindowsBorder.of(
    hasTitleBar: hasTitleBar,
    isWindows11: _win32!.isWindows11,
  );

  /// Whether any monitor shows [frame]. That of an app that is minimised is far
  /// off the desktop.
  bool _isOnScreen(WindowFrame frame) =>
      _win32 == null || monitorOf(frame, _win32.monitors()) != null;

  /// Remembers where the window is, or goes back to when it no longer fills the
  /// screen: the viewer may have put it there. Not while it is on its way to
  /// where the app wants it.
  void _keepFrame(_Mpv mpv) {
    if (!mpv.isSettled || mpv.isMoving || mpv.isPlaceOwed) return;
    if (_untold.any((trait) => trait.moves)) return;
    if (_win32 case final win32?) {
      final outer = mpv.outer = _outer(mpv, win32);
      if (outer == null) return;
      _frame = frameOnWindows(
        outer,
        monitors: win32.monitors(),
        border: _windowsBorder,
      );
    } else if ((_frame, mpv.size)
        case (final frame?, (:final width, :final height))
        when !mpv.fillsScreen) {
      // mpv says how big it is, but not where.
      _frame = frameOnLinux(frame, width: width, height: height, scale: _scale);
    }
  }

  /// The same on Windows, with the window's invisible borders. Null when nobody
  /// can say it.
  WindowFrame? _outer(_Mpv mpv, Win32Window win32) {
    final _Mpv(:handle, :outer) = mpv;
    final real = handle == null ? null : win32.frameOf(handle);
    if (real == null) return outer;
    if (!_wanted.contains(_Trait.fullscreen)) return real;
    // Full screen is mpv's own doing, so Windows can't tell what was before. That
    // doesn't count if the viewer has taken it to another monitor since.
    final monitors = win32.monitors();
    final monitor = monitorOf(real, monitors);
    return monitor == null ||
            outer != null && monitorOf(outer, monitors) == monitor
        ? outer
        : middleOf(monitors[monitor].workArea);
  }

  /// Ends when the window has done what mpv was told so far, and says whether it
  /// has the keyboard. It has a thread of its own, which mpv only waits for when
  /// it asks it something: vo.c, `run_control`.
  Future<bool> _windowIsThrough(_Mpv mpv) async {
    final hasKeyboard = await _get(mpv, 'focused') != false;
    mpv.isMoving = false;
    // What it was told just before may have brought it back, as leaving full
    // screen can: w32_common.c, `update_fullscreen_state`.
    if (mpv.isTakenOff) _dismiss(mpv);
    return hasKeyboard;
  }

  Future<void> _set(_Mpv mpv, String property, Object value) =>
      _answer(mpv.client.setProperty(property, value));

  Future<Object?> _get(_Mpv mpv, String property) =>
      _answer(mpv.client.getProperty(property));

  /// mpv's answer. Null when it refuses or has gone: the window makes do.
  static Future<Object?> _answer(Future<Object?> request) async {
    try {
      return await request;
    } on MpvException {
      return null;
    } on StateError {
      return null;
    }
  }

  Future<void> _patiently(
    Future<void> Function(_Patience patience) call,
  ) async {
    final patience = _Patience();
    _waiting.add(patience);
    final timer = Timer(_longestWait, () {
      patience
        ..isOver = true
        ..hasRunOut = true;
      _changed();
    });
    try {
      await call(patience);
    } finally {
      timer.cancel();
      _waiting.remove(patience);
    }
  }

  Future<void> _until(_Patience patience, bool Function() isSo) async {
    while (!patience.isOver && !isSo()) {
      await _change.future;
    }
  }

  /// Has all that waits look again.
  void _changed() {
    final change = _change;
    _change = Completer<void>();
    change.complete();
  }
}

/// Whether the app wants a window.
enum _Wish { none, withPicture, now }

/// What a window is like, in the order in which mpv is told.
enum _Trait {
  title('title', isState: false),
  place('geometry', isState: false, moves: true),
  minimized('window-minimized'),
  maximized('window-maximized', moves: true, event: WindowMaximizedChanged.new),
  fullscreen('fullscreen', moves: true, event: WindowFullscreenChanged.new),
  onTop('ontop', isState: false);

  const _Trait(
    this.property, {
    this.isState = true,
    this.moves = false,
    this.event,
  });

  /// What mpv calls it.
  final String property;

  /// Whether the viewer can change it too, so that mpv is asked to tell.
  final bool isState;

  /// Whether the window has another place or size with it.
  final bool moves;

  /// What the app hears when it changes. Null when it hears nothing.
  final EngineWindowEvent Function(bool isOn)? event;
}

/// How long one call goes on waiting.
final class _Patience {
  bool isOver = false;

  /// Whether that is so because the time was up.
  bool hasRunOut = false;
}

/// One mpv and its window.
final class _Mpv {
  _Mpv(this.client);

  final MpvClient client;
  StreamSubscription<MpvEvent>? events;

  /// Whether a step is under way.
  bool isBusy = false;

  /// Whether mpv has a window with something in it.
  bool isUp = false;

  /// Whether mpv has said by now how that window came up.
  bool isKnown = false;

  /// Whether the window came up in full screen, and hasn't left it yet.
  bool cameUpFull = false;

  /// Whether the new window was looked at.
  bool isSettled = false;

  /// The states that are on by mpv's word.
  final said = <_Trait>{};

  bool get isMinimized => said.contains(_Trait.minimized);
  bool get isMaximized => said.contains(_Trait.maximized);
  bool get isFullscreen => said.contains(_Trait.fullscreen);
  bool get fillsScreen => isMaximized || isFullscreen;

  /// The window's number on Windows. mpv has it before the window is up.
  int? handle;

  /// Whether mpv keeps the window when nothing plays.
  bool isHeld = false;

  /// Whether the window is on its way out. The next one waits until it has gone.
  bool isGoing = false;

  /// Whether it is off the screen already, though mpv still has it.
  bool isTakenOff = false;

  /// Whether it is there, but nobody can see it yet.
  bool isCloaked = false;
  Timer? cloakTimer;

  /// Whether the viewer can see the window, or could if it weren't minimised.
  bool get isShown => isUp && !isTakenOff && !isCloaked;

  /// How many times the engine is being told to stop the film.
  int stops = 0;

  /// Where the window has to be on Windows, or was when somebody last looked, its
  /// invisible borders included. Full screen doesn't count.
  WindowFrame? outer;

  /// Whether the window may not have done yet what mpv was told of its place.
  /// Only Windows can be asked.
  bool isMoving = false;

  /// Whether the window has yet to be moved to [outer], since it was no plain one
  /// when it was told its place.
  bool isPlaceOwed = false;

  /// How big the window's content is by mpv's word, in the screen's own pixels.
  /// Null when mpv hasn't said it since the window was to change.
  ({int width, int height})? size;

  /// Whether mpv has a geometry that it must forget, and whether the window has
  /// been in its place for a second.
  bool isPlaceSet = false;
  bool isPlaceOld = false;
  Timer? placeTimer;

  /// Whether Wayland draws a title bar. Null when mpv hasn't said.
  bool? hasBorder;

  /// Whether nothing is left of a window that was on its way out.
  bool get hasGone => !isHeld && !isUp && handle == null && stops == 0;

  void letGo() {
    placeTimer?.cancel();
    cloakTimer?.cancel();
    unawaited(events?.cancel());
  }
}
