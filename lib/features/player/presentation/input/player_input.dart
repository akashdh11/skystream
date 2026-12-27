import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show FocusNode, KeyEventResult;

import '../../application/playback_notifier.dart';
import '../../application/player_ui_controller.dart';
import '../../application/volume_controller.dart';
import '../view_models/player_shortcuts.dart';
import '../view_models/player_stops.dart' show PlayerStop;
import 'film_focus.dart';
import 'player_readout.dart';
import 'seek_steps.dart';
import 'speed_hold.dart';

/// What the controls ask of the rest of the player: whatever the engine can't
/// do by itself.
abstract interface class PlayerCommands {
  /// Plays, also when that takes opening the source anew.
  void play();
  void pause();

  /// The one the button doesn't show just now.
  void togglePlay();

  void nextEpisode();
  void previousEpisode();

  /// Changes to the next subtitle, after the last one to none, or to the next
  /// audio track. Null when there is nothing to change to.
  SaidTrack? nextTrack({required bool audio});

  void openOptions();
  void toggleStats();
  void toggleFullscreen();

  /// Fills the window with the picture, or shows [all] of it. Null where it does
  /// already, or can't.
  SaidFit? fill({required bool all});

  /// Closes what is open, then full screen, then the player.
  void back();

  /// Closes the player, whatever is open.
  void leave();
}

/// Does what the keys say ([PlayerShortcuts]), wherever they come from: Flutter
/// ([onKey]) or mpv's own window ([press]).
final class PlayerInput {
  PlayerInput({
    required this.playback,
    required this.ui,
    required this.focus,
    required this.steps,
    required this.volume,
    required this.hold,
    required this.commands,
    this.onPress,
    this.mac = false,
    this.ownsVolumeKeys = false,
  }) {
    ui.chrome
      ..keyIsInBars = (() => focus.onBars != null && (!remote || _moved))
      ..addListener(_onChrome);
  }

  final PlaybackNotifier playback;
  final PlayerUiController ui;
  final FilmFocus focus;
  final SeekSteps steps;
  final VolumeController volume;
  final SpeedHold hold;
  final PlayerCommands commands;

  /// Presses a button that hasn't got the focus any more.
  final void Function(PlayerStop stop)? onPress;

  /// See [KeyScene].
  bool remote = false;
  bool ended = false;
  bool small = false;
  final bool mac;
  final bool ownsVolumeKeys;

  /// How long a key after the skip chip or a card has taken the focus was still
  /// meant for what had it before. So is a press on what has taken another
  /// button's place (`FilmPrompts.hintSettles`).
  static const chipSettles = Duration(milliseconds: 500);

  /// While Space is down: whether that has turned out to be a hold. On a paused
  /// film it is none, and stays a press.
  bool? _spaceHeld;
  Timer? _chipCame;

  /// Whether a key has moved the focus since the bars came. With a remote's keys
  /// it is on one of them from the start.
  bool _moved = false;

  void _onChrome() {
    if (!ui.chrome.value) _moved = false;
  }

  /// Whether a playing film was asked for one picture more, which pauses it.
  bool _oneMore = false;

  /// Whether the pause that has just come is that one. Whoever goes from picture
  /// to picture wants nothing over them.
  bool takeOneMore() {
    final asked = _oneMore;
    _oneMore = false;
    return asked;
  }

  /// What had the focus before a card took it.
  PlayerStop? _from;

  /// Whether a card has come so lately that nobody can have meant it yet: a key
  /// does what it did before the card, or nothing.
  bool get cardJustCame => _chipCame != null && _isCard;
  bool _isCard = false;

  /// Whether it took the focus by itself. Where the viewer brings it, the card
  /// has been seen.
  bool _tookFocus = false;

  /// Whether the viewer has moved the focus with a key since then.
  bool _wentThere = false;

  /// The keys that are down, and whether each was pressed as one of a card's
  /// own. A key that is held says nothing to a card it wasn't pressed on.
  final _down = <PlayerKey, bool>{};

  PlayerReadout get _readout => steps.readout;

  /// Whether the viewer is in the middle of something.
  bool get holds => _down.isNotEmpty || hold.on || steps.bar.value.scrub.on;

  /// The chip that skips has just taken the focus.
  void chipCame() => _came(card: false);

  /// A card has just come. The focus was on [from], and is on the card now if
  /// that [tookFocus].
  void cardCame(PlayerStop? from, {required bool tookFocus}) =>
      _came(card: true, from: from, tookFocus: tookFocus);

  void _came({required bool card, PlayerStop? from, bool tookFocus = false}) {
    _isCard = card;
    _tookFocus = tookFocus;
    _wentThere = false;
    _from = from;
    _chipCame?.cancel();
    _chipCame = Timer(chipSettles, () => _chipCame = null);
  }

  /// For the node round the whole player.
  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    final key = PlayerKey.flutter(event.logicalKey);
    if (key == null) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    final answer = press(
      key,
      switch (event) {
        KeyUpEvent() => KeyPhase.up,
        KeyRepeatEvent() => KeyPhase.repeat,
        _ => KeyPhase.down,
      },
      mods: KeyMods(
        shift: keyboard.isShiftPressed,
        control: keyboard.isControlPressed,
        alt: keyboard.isAltPressed,
        meta: keyboard.isMetaPressed,
      ),
    );
    return answer.handled ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// One key, and what came of it. A [KeyDoes.press] is left to the caller: only
  /// that knows the button that has the focus. Whoever tells of a key that went
  /// down tells of its release, too.
  KeyAnswer press(
    PlayerKey key,
    KeyPhase phase, {
    KeyMods mods = KeyMods.none,
  }) {
    final onCard = (focus.at?.onCard ?? false) && !_isFilmsSpace(key);
    final ofCard = onCard && PlayerShortcuts.ofCard(key);
    final early = ofCard && cardJustCame && _tookFocus;
    final goesOn = phase == KeyPhase.repeat && _down[key] == ofCard;
    if (phase == KeyPhase.up) _down.remove(key);
    if (phase == KeyPhase.down) _down[key] = ofCard && !early;
    final answer = PlayerShortcuts.of(
      key,
      phase,
      KeyScene(
        remote: remote,
        controls: ui.chromeMode.value,
        focus: early ? _from : focus.onBars,
        onCard: onCard && !early,
        mac: mac,
        ownsVolumeKeys: ownsVolumeKeys,
        spaceHeld: _spaceHeld != null,
        justCame: _chipCame != null,
        locked: ui.locked.value,
        ended: ended,
        small: small,
      ),
      mods: mods,
    );
    if (phase == KeyPhase.repeat &&
        !goesOn &&
        answer.handled &&
        answer.does != KeyDoes.holdOn) {
      _down.remove(key);
      return KeyAnswer.swallow;
    }
    if (early) {
      switch (answer.does) {
        case KeyDoes.press:
          if (_from case final from?) onPress?.call(from);
          return KeyAnswer.swallow;
        // From a button that hasn't got the focus any more.
        case KeyDoes.move:
          return KeyAnswer.swallow;
        case _:
      }
    }
    // The end of a hold is no press: it brings nothing up.
    final ends = answer.does == KeyDoes.letGo && (_spaceHeld ?? false);
    _do(answer, held: phase == KeyPhase.repeat);
    if (!ends) {
      switch (answer.shows) {
        case ChromeMode.full:
          ui.chrome.poke();
        case ChromeMode.seekBar:
          ui.showSeekBar();
        case ChromeMode.hidden || null:
          break;
      }
      if (answer.enters case final way?) {
        _wentThere = true;
        focus.enter(way);
      }
    }
    return answer;
  }

  /// Once the film is over Close has the focus without anybody having gone
  /// there. Space plays the film until then, and does so still. On a button that
  /// the viewer has gone to it presses that one.
  bool _isFilmsSpace(PlayerKey key) =>
      key == PlayerKey.space &&
      ended &&
      !_wentThere &&
      focus.at == PlayerStop.close;

  /// Nobody tells that a key came up: the app has gone to the background,
  /// something lies over the player, the screen has been locked or the film is
  /// over.
  void letGo() {
    spendKeys();
    _letGoOfSpace();
  }

  /// Back ends what is held: such a key does nothing more until it is pressed
  /// anew.
  void spendKeys() => _down.clear();

  void _letGoOfSpace() {
    _spaceHeld = null;
    hold.end();
  }

  void _do(KeyAnswer answer, {required bool held}) {
    final amount = answer.amount;
    switch (answer.does) {
      case KeyDoes.none || KeyDoes.swallow || KeyDoes.press || KeyDoes.show:
        break;
      case KeyDoes.togglePlayback:
        commands.togglePlay();
      case KeyDoes.play:
        commands.play();
      case KeyDoes.pause:
        commands.pause();
      case KeyDoes.hold:
        _spaceHeld = false;
      case KeyDoes.holdOn:
        _spaceHeld = playback.value.isPlaying;
        hold.start();
      case KeyDoes.letGo:
        final held = _spaceHeld ?? false;
        _letGoOfSpace();
        if (!held) commands.togglePlay();
      case KeyDoes.step:
        steps.steps(amount, held: held);
      case KeyDoes.seconds:
        steps.by(Duration(seconds: amount), held: held);
      case KeyDoes.volume:
        _readout.say(SaidVolume(volume.step(amount)));
      case KeyDoes.mute:
        _readout.say(SaidVolume(volume.toggleMute()));
      case KeyDoes.rate:
        _setRate(playback.value.rate + amount / 10);
      case KeyDoes.normalRate:
        _setRate(1);
      case KeyDoes.subtitleDelay:
        _moveSubtitles(Duration(milliseconds: amount));
      case KeyDoes.nextSubtitle:
        if (commands.nextTrack(audio: false) case final said?) {
          _readout.say(said);
        }
      case KeyDoes.nextAudio:
        if (commands.nextTrack(audio: true) case final said?) {
          _readout.say(said);
        }
      case KeyDoes.nextEpisode:
        commands.nextEpisode();
      case KeyDoes.previousEpisode:
        commands.previousEpisode();
      case KeyDoes.frameStep:
        if (playback.capabilities.frameStep) {
          _oneMore = !playback.value.paused;
          unawaited(playback.engine.frameStep());
        }
      case KeyDoes.fullscreen:
        commands.toggleFullscreen();
      case KeyDoes.options:
        commands.openOptions();
      case KeyDoes.stats:
        commands.toggleStats();
      case KeyDoes.back:
        // With a keyboard the first one lets go of the button Tab went to.
        if (!remote && focus.onBars != null) {
          focus.park();
        } else if (remote || !cardJustCame || !_tookFocus || _from == null) {
          commands.back();
        }
      case KeyDoes.leave:
        commands.leave();
      case KeyDoes.move:
        _moved = true;
        _wentThere = true;
        focus.move(answer.move!);
    }
  }

  void _setRate(double rate) {
    if (hold.on || !hold.possible) return;
    final can = playback.capabilities;
    // In tenths, so that ten of them are one.
    final double to = ((rate * 10).round() / 10).clamp(
      can.minRate,
      can.maxRate,
    );
    unawaited(playback.setRate(to));
    _readout.say(SaidRate(to));
  }

  void _moveSubtitles(Duration by) {
    if (!playback.capabilities.subtitleDelay) return;
    final to = playback.value.subtitleDelay + by;
    unawaited(playback.setDelays(subtitles: to));
    _readout.say(SaidSubtitleDelay(to));
  }

  void dispose() {
    _chipCame?.cancel();
    ui.chrome.removeListener(_onChrome);
  }
}
