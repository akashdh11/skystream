/// Back, the screen lock and the bars: what the player's screen decides by
/// itself, with no session to ask.
library;

import 'dart:async';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show BuildContext, FocusScopeNode, ModalRoute, Navigator;

import 'chrome_visibility_controller.dart';
import 'player_kept.dart';
import 'player_view_state.dart';

/// How much of the bars is up.
enum ChromeMode {
  hidden,

  /// The seek bar alone, as a remote's seek with the bars down shows it.
  seekBar,
  full,
}

/// What a press of Back came to.
enum PlayerBackStep {
  /// The press was spent, and nothing is left to do: the same press arriving
  /// again, or the first of the two that leave a locked screen.
  swallowed,

  /// The panel closed, or went back a step.
  overlayClosed,

  /// The bars went.
  chromeHidden,

  /// It means what Back means anywhere: leave the player.
  leave,
}

/// How long after Back has put the bars away, or closed something it reached as
/// a key ([PlayerUiController.backTaken]), a second Back is taken for the same
/// press. Some televisions deliver one press twice — as a key event and
/// as a `popRoute` in the same frame — and without this the echo would pop the
/// route the first delivery had just decided to keep. Short enough not to eat
/// a deliberate second press.
const Duration _kBackEcho = Duration(milliseconds: 300);

/// How long a locked screen gives the viewer to confirm that Back really did
/// mean "leave", after the first press was spent revealing the unlock chip.
///
/// Longer than [_kBackEcho], so the same-press echo is always swallowed
/// inside it.
const Duration _kLockBackEscape = Duration(seconds: 2);

/// The state of one player's screen that is no part of what plays: whether the
/// bars are up, whether the screen is locked, and what the next Back does.
///
/// The screen makes it and disposes of it. It outlives the controls, which come
/// and go with the picture across every failover and episode advance.
class PlayerUiController {
  PlayerUiController({
    required bool Function() isPlaying,
    required bool Function() isWaiting,
  }) : _isWaiting = isWaiting,
       chrome = ChromeVisibilityController(
         isPlaying: () => isPlaying() && !isWaiting(),
       ) {
    chrome.addListener(_followChrome);
    for (final part in [_chromeMode, _panelUp, locked]) {
      part.addListener(_followShown);
    }
    // The lock is lent to the controls, so [clearLock] is not the only thing
    // that writes it. Subscribed here so the off transition is owned in one
    // place no matter who made it - see [_onUnlocked].
    locked.addListener(_onUnlocked);
  }

  /// Where the card of the next episode stands, in the player's own dp, while it
  /// is up. The lines of the film keep clear of it, and they aren't the
  /// controls'.
  final ValueNotifier<Rect?> cardAt = ValueNotifier(null);

  /// The same of whatever is asked in that corner, the chip that skips as well. A
  /// toast keeps clear of it.
  final ValueNotifier<Rect?> cornerAt = ValueNotifier(null);

  /// Whether the film waits for its data, as after a jump. What is up of the
  /// bars stays until it goes on: it says where to.
  final bool Function() _isWaiting;

  /// Whether the bars are up. Not the controls' own: Back puts them away
  /// before it ever leaves (see [back]).
  final ChromeVisibilityController chrome;

  /// What the viewer has set, which must not go with the controls.
  final PlayerKept kept = PlayerKept();

  /// How much of the bars the viewer has called up.
  ValueListenable<ChromeMode> get chromeMode => _chromeMode;
  late final ValueNotifier<ChromeMode> _chromeMode = ValueNotifier<ChromeMode>(
    chrome.value ? ChromeMode.full : ChromeMode.hidden,
  );

  /// How much of them is drawn: as [chromeMode] has it, but nothing behind the
  /// lock or beside the panel. What keeps clear of the bars goes by this.
  ValueListenable<ChromeMode> get shown => _shown;
  late final _shown = ValueNotifier<ChromeMode>(_shownNow);

  ChromeMode get _shownNow =>
      _panelUp.value || locked.value ? ChromeMode.hidden : _chromeMode.value;

  /// Whether the chip that unlocks is up, in the bars' place.
  ValueListenable<bool> get unlockUp => _unlockUp;
  late final _unlockUp = ValueNotifier<bool>(_unlockUpNow);

  bool get _unlockUpNow =>
      locked.value && !_panelUp.value && _chromeMode.value == ChromeMode.full;

  void _followShown() {
    _shown.value = _shownNow;
    _unlockUp.value = _unlockUpNow;
  }

  /// Runs while the seek bar is up without the rest.
  Timer? _seekBarAlone;

  /// A seek while the bars are down: the seek bar alone comes up, for as long
  /// after the last one as the bars would, or as the film waits there. With the
  /// bars up, they stay.
  void showSeekBar() {
    if (_disposed) return;
    if (chrome.value) return chrome.poke();
    _seekBarAlone?.cancel();
    _seekBarAlone = Timer(
      chrome.hideAfter,
      () => _isWaiting() ? showSeekBar() : _hideSeekBar(),
    );
    _chromeMode.value = ChromeMode.seekBar;
  }

  void _hideSeekBar() {
    _seekBarAlone?.cancel();
    _seekBarAlone = null;
    _chromeMode.value = chrome.value ? ChromeMode.full : ChromeMode.hidden;
  }

  void _followChrome() => _hideSeekBar();

  /// Whether the screen is locked against accidental touches.
  ///
  /// Not the controls' own: Back is decided in [back], which has to be able to
  /// read this, and it outlives the controls, which are rebuilt on every
  /// failover and episode advance.
  ///
  /// Lent to the controls only where the device offers a lock
  /// (`PlayerCapabilities.lock`), so there is no padlock on a television or a
  /// desktop. Never written from here except to clear it; only the padlock sets
  /// it.
  final ValueNotifier<bool> locked = ValueNotifier<bool>(false);

  /// Whether the options panel lies over the film, and the bars are away for it.
  ///
  /// Not the controls' own, as [locked]: a source that is picked in the panel
  /// takes the picture and the controls away under it, and the next ones come up
  /// under the same panel.
  ValueListenable<bool> get panelUp => _panelUp;
  final _panelUp = ValueNotifier<bool>(false);

  void onPanel({required bool up}) {
    if (!_disposed) _panelUp.value = up;
  }

  /// Whether the people who watch together stand beside the film. It is narrower
  /// meanwhile, and all that lies over it goes on. A window that hasn't the room
  /// for them has them in a panel over the film instead ([panelUp]).
  ValueListenable<bool> get partyBeside => _partyBeside;
  final _partyBeside = ValueNotifier<bool>(false);

  void onPartyBeside({required bool up}) {
    if (!_disposed) _partyBeside.value = up;
  }

  /// Has the focus while somebody writes to them, or chooses something there: the
  /// keys aren't the film's then.
  final partyFocus = FocusScopeNode(debugLabel: 'player-party');

  bool _pipBeside = false;

  /// Whether the picture is in a small window beside the app. The page has none
  /// to look at then, so the bars stay.
  void onPipBeside({required bool on}) {
    if (_disposed || on == _pipBeside) return;
    _pipBeside = on;
    on ? chrome.poke(hold: true) : chrome.release();
  }

  /// The panel's own context while it is open, so Back has something to close.
  /// Null whenever the video is the only thing on screen.
  BuildContext? sheetContext;

  /// Armed when Back has just put the bars away, or closed something it reached
  /// as a key; while it runs a second Back is the same press arriving again. A
  /// Timer rather than a timestamp so teardown can cancel it and the test clock
  /// can run it out.
  Timer? _backEcho;

  /// The window in which a second Back means "I really do want out".
  ///
  /// Armed by the first Back arriving on a locked screen, which is spent on
  /// revealing the unlock chip. Deliberately separate from [_backEcho]:
  /// merging them would make one press delivered twice read as an escape.
  Timer? _lockEscape;

  bool _disposed = false;

  /// Back, from the remote, the gesture or the on-screen button alike: does
  /// what there is to do in the player, and says what that was. Only
  /// [PlayerBackStep.leave] leaves something to the caller.
  ///
  /// [fromChrome] marks the arrow in the top bar. The viewer can only press it
  /// while the bars are up, so answering by taking the bars away would be the
  /// one wrong reading of the press.
  ///
  /// The lock comes first, ahead of everything including [_dismissOverlay]:
  /// nothing the screen could have open is reachable from behind a lock, and a
  /// press that got past it to pop the route would make the lock decorative.
  PlayerBackStep back({
    required bool fromChrome,
    required PlayerViewState view,
  }) {
    if (locked.value && _lockedBack()) return PlayerBackStep.swallowed;
    if (_dismissOverlay()) return PlayerBackStep.overlayClosed;
    if (!fromChrome) {
      // Whether or not the bars are up: it is the same press again.
      if (_backEcho?.isActive ?? false) return PlayerBackStep.swallowed;
      if (_partyBeside.value) {
        backTaken();
        _partyBeside.value = false;
        return PlayerBackStep.overlayClosed;
      }
      if (_hideChrome(view)) return PlayerBackStep.chromeHidden;
    }
    return PlayerBackStep.leave;
  }

  /// Something over the picture held the remote's focus, took Back as a key
  /// and closed itself with it. The same press may still arrive as a pop: it
  /// is spent, and [back] swallows it.
  void backTaken() {
    if (_disposed) return;
    _backEcho?.cancel();
    _backEcho = Timer(_kBackEcho, () {});
  }

  /// What Back does on a locked screen: two presses to get out.
  ///
  /// Reports whether the press was spent here. The first press reveals the
  /// unlock chip and nothing else. A second press inside [_kLockBackEscape]
  /// takes the lock off and falls through to the ordinary pop, so a viewer who
  /// cannot find the chip is never trapped.
  ///
  /// [_backEcho] is consulted first: some devices deliver one press twice, and
  /// the second delivery must not be read as the deliberate second press.
  bool _lockedBack() {
    if (_backEcho?.isActive ?? false) return true;
    if (_lockEscape?.isActive ?? false) {
      // Second press, and it means it. The lock comes off here rather than in
      // dispose so that the fall-through is an ordinary Back on an ordinary
      // player, with no locked state left behind for a route that may yet
      // refuse to pop.
      clearLock();
      return false;
    }
    _backEcho = Timer(_kBackEcho, () {});
    _lockEscape = Timer(_kLockBackEscape, () {});
    // poke(), never keepAlive() and never toggle(). keepAlive is a no-op while
    // the chrome is down, which is exactly when Back is pressed on a screen
    // that has been locked and left alone; toggle() would take the chip away
    // again on the press after.
    chrome.poke();
    return true;
  }

  /// Takes the lock off from the player's own paths - a failover, a terminal
  /// failure, picture-in-picture, and the two-press escape itself.
  ///
  /// Guarded because teardown can still reach it, and the notifier is disposed
  /// in [dispose].
  ///
  /// Writes the flag and nothing else; everything that follows from the lock
  /// coming off lives in [_onUnlocked].
  void clearLock() {
    if (_disposed) return;
    locked.value = false;
  }

  /// The one owner of the lock's off transition, whichever writer made it:
  /// [clearLock], or the controls' unlock chip.
  ///
  /// The Back timers go off with the lock. [_lockEscape] left armed would make
  /// the next Back on a freshly re-locked screen count as the second press of
  /// a sequence the viewer never started; [_backEcho] left armed would swallow
  /// a Back for 300 ms after an unlock.
  ///
  /// Hung off the notifier rather than written into [clearLock] because the
  /// flag has two writers, and a reset on one call path is one the other can
  /// bypass. Only a real edge fires it, so repeated [clearLock] calls over an
  /// already-unlocked screen cost nothing.
  void _onUnlocked() {
    // Nothing on a locked screen is to be pressed by accident.
    if (locked.value) return onPartyBeside(up: false);
    _lockEscape?.cancel();
    _lockEscape = null;
    _backEcho?.cancel();
    _backEcho = null;
  }

  /// On a television Back with the bars up means "put the bars away", and only
  /// Back over bare video means "leave". Reports whether the press was spent
  /// on that. Paused or playing alike: [ChromeVisibilityController] hides on
  /// demand through `toggle()` even though its clock refuses to auto-hide over
  /// a still picture.
  ///
  /// A phone is left out: it has a tap to dismiss the bars with, and a swipe
  /// that only cleared the chrome would read as the gesture failing.
  bool _hideChrome(PlayerViewState view) {
    // The ended card unmounts the whole controls subtree, so there are no bars
    // left to put away and the press belongs to the pop. `ended` is a
    // paused-looking state with the chrome flag wherever the last nudge left
    // it, so it has to be excluded explicitly.
    if (view.ended != null) return false;
    if (!view.capabilities.backHidesChrome ||
        view.stage != PlayerStage.playing ||
        !view.pictureUp ||
        view.appInPip) {
      return false;
    }
    if (_seekBarAlone != null) {
      _backEcho = Timer(_kBackEcho, () {});
      _hideSeekBar();
      return true;
    }
    // Whatever holds them: the key of this very press does, too.
    if (!chrome.value) return false;
    _backEcho = Timer(_kBackEcho, () {});
    chrome.dismiss();
    return true;
  }

  /// Closes whatever the screen has over the video, and reports whether there
  /// was anything to close.
  ///
  /// The panel is a route of its own and usually pops itself, but on a
  /// television Back also arrives as a key event; without one guarded path a
  /// single press can dismiss the panel and leave the player in the same
  /// frame.
  bool _dismissOverlay() {
    final sheet = sheetContext;
    if (sheet == null || !sheet.mounted) return false;
    // `mounted` is not enough: through the panel's exit transition its element
    // is still mounted while its route is no longer the current one, so a
    // second Back arriving mid-animation would pop the player out from under
    // the closing panel.
    if (!(ModalRoute.of(sheet)?.isCurrent ?? false)) return false;
    // maybePop rather than pop: the panel may be a step in - on the online
    // search - and Back from a step is a step back, which the panel's own
    // PopScope answers. From its tabs the pop goes through and closes it, and
    // whoever opened it lets go of [sheetContext] once it has.
    unawaited(Navigator.of(sheet).maybePop());
    return true;
  }

  /// After the session's end, and after the controls, which unmount first and
  /// stop listening.
  void dispose() {
    _disposed = true;
    _backEcho?.cancel();
    _lockEscape?.cancel();
    _seekBarAlone?.cancel();
    // Its hide clock is still armed and nothing else would stop it.
    chrome
      ..removeListener(_followChrome)
      ..dispose();
    _chromeMode.dispose();
    _panelUp.dispose();
    _partyBeside.dispose();
    partyFocus.dispose();
    _shown.dispose();
    _unlockUp.dispose();
    cardAt.dispose();
    cornerAt.dispose();
    locked
      ..removeListener(_onUnlocked)
      ..dispose();
    kept.dispose();
  }
}
