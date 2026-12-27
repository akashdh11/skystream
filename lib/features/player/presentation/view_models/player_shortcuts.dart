import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../../application/player_ui_controller.dart' show ChromeMode;
import 'player_stops.dart';

/// A key of a remote, a keyboard or a game controller, by what is on it.
/// Flutter's keys ([flutter]) and those of mpv's own window ([mpv]) both come
/// down to one, so that every key does the same in either.
enum PlayerKey {
  /// The middle of a remote's ring, Enter, a controller's A.
  ok,
  space,
  left,
  right,
  up,
  down,
  tab,
  escape,

  playPause,
  play,
  pause,
  stop,
  next,
  previous,
  fastForward,
  rewind,
  shoulderLeft,
  shoulderRight,
  volumeUp,
  volumeDown,
  volumeMute,

  b,
  e,
  f,
  g,
  h,
  i,
  j,
  k,
  l,
  m,
  n,
  o,
  p,
  v,
  equal,
  bracketLeft,
  bracketRight,
  f11;

  /// Null for a key the player has no use for. The system's Back is one of
  /// them: it arrives as a pop, too, and is answered there.
  static PlayerKey? flutter(LogicalKeyboardKey key) => _flutter[key];

  /// The key that mpv calls [name], with what is held beside it: `Shift+LEFT`.
  /// Shift with a letter arrives as the capital letter.
  static ({PlayerKey key, KeyMods mods})? mpv(String name) {
    var rest = name;
    var shift = false, control = false, alt = false, meta = false;
    // A plus of its own stays: "Shift++".
    while (rest.length > 1) {
      final end = rest.indexOf('+', 1);
      if (end < 0) break;
      switch (rest.substring(0, end).toLowerCase()) {
        case 'shift':
          shift = true;
        case 'ctrl':
          control = true;
        case 'alt':
          alt = true;
        case 'meta':
          meta = true;
        default:
          return null;
      }
      rest = rest.substring(end + 1);
    }
    if (rest.length == 1 && rest != rest.toLowerCase()) {
      shift = true;
      rest = rest.toLowerCase();
    }
    final key = _mpv[rest];
    if (key == null) return null;
    final mods = KeyMods(shift: shift, control: control, alt: alt, meta: meta);
    return (key: key, mods: mods);
  }
}

final Map<LogicalKeyboardKey, PlayerKey> _flutter = {
  LogicalKeyboardKey.select: PlayerKey.ok,
  LogicalKeyboardKey.enter: PlayerKey.ok,
  LogicalKeyboardKey.numpadEnter: PlayerKey.ok,
  LogicalKeyboardKey.gameButtonA: PlayerKey.ok,
  LogicalKeyboardKey.space: PlayerKey.space,
  LogicalKeyboardKey.arrowLeft: PlayerKey.left,
  LogicalKeyboardKey.arrowRight: PlayerKey.right,
  LogicalKeyboardKey.arrowUp: PlayerKey.up,
  LogicalKeyboardKey.arrowDown: PlayerKey.down,
  LogicalKeyboardKey.tab: PlayerKey.tab,
  LogicalKeyboardKey.escape: PlayerKey.escape,
  LogicalKeyboardKey.mediaPlayPause: PlayerKey.playPause,
  LogicalKeyboardKey.mediaPlay: PlayerKey.play,
  LogicalKeyboardKey.mediaPause: PlayerKey.pause,
  LogicalKeyboardKey.mediaStop: PlayerKey.stop,
  LogicalKeyboardKey.mediaTrackNext: PlayerKey.next,
  LogicalKeyboardKey.mediaTrackPrevious: PlayerKey.previous,
  LogicalKeyboardKey.mediaFastForward: PlayerKey.fastForward,
  LogicalKeyboardKey.mediaRewind: PlayerKey.rewind,
  LogicalKeyboardKey.gameButtonLeft1: PlayerKey.shoulderLeft,
  LogicalKeyboardKey.gameButtonRight1: PlayerKey.shoulderRight,
  LogicalKeyboardKey.audioVolumeUp: PlayerKey.volumeUp,
  LogicalKeyboardKey.audioVolumeDown: PlayerKey.volumeDown,
  LogicalKeyboardKey.audioVolumeMute: PlayerKey.volumeMute,
  LogicalKeyboardKey.keyB: PlayerKey.b,
  LogicalKeyboardKey.keyE: PlayerKey.e,
  LogicalKeyboardKey.keyF: PlayerKey.f,
  LogicalKeyboardKey.keyG: PlayerKey.g,
  LogicalKeyboardKey.keyH: PlayerKey.h,
  LogicalKeyboardKey.keyI: PlayerKey.i,
  LogicalKeyboardKey.keyJ: PlayerKey.j,
  LogicalKeyboardKey.keyK: PlayerKey.k,
  LogicalKeyboardKey.keyL: PlayerKey.l,
  LogicalKeyboardKey.keyM: PlayerKey.m,
  LogicalKeyboardKey.keyN: PlayerKey.n,
  LogicalKeyboardKey.keyO: PlayerKey.o,
  LogicalKeyboardKey.keyP: PlayerKey.p,
  LogicalKeyboardKey.keyV: PlayerKey.v,
  LogicalKeyboardKey.equal: PlayerKey.equal,
  LogicalKeyboardKey.bracketLeft: PlayerKey.bracketLeft,
  LogicalKeyboardKey.bracketRight: PlayerKey.bracketRight,
  LogicalKeyboardKey.f11: PlayerKey.f11,
};

const Map<String, PlayerKey> _mpv = {
  'ENTER': PlayerKey.ok,
  'KP_ENTER': PlayerKey.ok,
  'SPACE': PlayerKey.space,
  'LEFT': PlayerKey.left,
  'RIGHT': PlayerKey.right,
  'UP': PlayerKey.up,
  'DOWN': PlayerKey.down,
  'TAB': PlayerKey.tab,
  'ESC': PlayerKey.escape,
  'PLAYPAUSE': PlayerKey.playPause,
  'PLAY': PlayerKey.play,
  'PAUSE': PlayerKey.pause,
  'STOP': PlayerKey.stop,
  'NEXT': PlayerKey.next,
  'PREV': PlayerKey.previous,
  'FORWARD': PlayerKey.fastForward,
  'REWIND': PlayerKey.rewind,
  'VOLUME_UP': PlayerKey.volumeUp,
  'VOLUME_DOWN': PlayerKey.volumeDown,
  'MUTE': PlayerKey.volumeMute,
  'b': PlayerKey.b,
  'e': PlayerKey.e,
  'f': PlayerKey.f,
  'g': PlayerKey.g,
  'h': PlayerKey.h,
  'i': PlayerKey.i,
  'j': PlayerKey.j,
  'k': PlayerKey.k,
  'l': PlayerKey.l,
  'm': PlayerKey.m,
  'n': PlayerKey.n,
  'o': PlayerKey.o,
  'p': PlayerKey.p,
  'v': PlayerKey.v,
  '=': PlayerKey.equal,
  '[': PlayerKey.bracketLeft,
  ']': PlayerKey.bracketRight,
  'F11': PlayerKey.f11,
};

/// What is held down beside a key.
@immutable
final class KeyMods {
  const KeyMods({
    this.shift = false,
    this.control = false,
    this.alt = false,
    this.meta = false,
  });

  static const none = KeyMods();

  final bool shift;
  final bool control;
  final bool alt;

  /// ⌘, or the Windows key.
  final bool meta;

  /// Whether the key is a shortcut of the system or of the window, so not a
  /// plain key of ours.
  bool get chord => control || alt || meta;

  @override
  bool operator ==(Object other) =>
      other is KeyMods &&
      other.shift == shift &&
      other.control == control &&
      other.alt == alt &&
      other.meta == meta;

  @override
  int get hashCode => Object.hash(shift, control, alt, meta);
}

enum KeyPhase { down, repeat, up }

/// What a key's meaning hangs on besides the key.
@immutable
final class KeyScene {
  const KeyScene({
    required this.remote,
    this.controls = ChromeMode.full,
    this.focus,
    this.onCard = false,
    this.mac = false,
    this.ownsVolumeKeys = false,
    this.spaceHeld = false,
    this.justCame = false,
    this.locked = false,
    this.ended = false,
    this.small = false,
  });

  /// A TV, or a desktop in "Full screen mode".
  final bool remote;
  final ChromeMode controls;

  /// The stop on the bars that has the focus. Null: none, and the keys are the
  /// film's.
  final PlayerStop? focus;

  /// Whether a card that asks something has it.
  final bool onCard;
  final bool mac;

  /// `PlayerCapabilities.ownsVolumeKeys`.
  final bool ownsVolumeKeys;

  /// Whether a [KeyDoes.hold] waits for its [KeyDoes.letGo].
  final bool spaceHeld;

  /// Whether the skip chip has taken the focus, or a card has come, so lately
  /// that nobody can have meant it yet.
  final bool justCame;

  /// Whether the screen is locked. [controls] is then the chip that unlocks it.
  final bool locked;

  /// Whether the film is over and its card is up.
  final bool ended;

  /// Whether the window is too small for that card (`SmallWindow`): there is a
  /// Play button then, which starts the film over.
  final bool small;
}

/// What a key asks for.
enum KeyDoes {
  /// Nothing. It belongs to whoever is next in line: the system, or the button
  /// that has the focus.
  none,

  /// Nothing, and nobody else may act on it either.
  swallow,

  togglePlayback,
  play,
  pause,

  /// Space went down. Whether that is a press or a hold shows later.
  hold,

  /// It is held: double speed until it is let go.
  holdOn,

  /// It was let go: the end of the hold, or a press, which plays or pauses.
  letGo,

  /// [KeyAnswer.amount] of the viewer's seek steps, back when negative.
  step,

  /// [KeyAnswer.amount] seconds, back when negative.
  seconds,

  /// [KeyAnswer.amount] percent louder, quieter when negative.
  volume,
  mute,

  /// [KeyAnswer.amount] tenths faster, slower when negative.
  rate,
  normalRate,

  /// [KeyAnswer.amount] milliseconds later, earlier when negative.
  subtitleDelay,
  nextSubtitle,
  nextAudio,
  nextEpisode,
  previousEpisode,
  frameStep,
  fullscreen,
  options,
  stats,

  /// Closes what is open, then full screen, then the player.
  back,

  /// Leaves the player.
  leave,

  /// Moves the focus: [KeyAnswer.move].
  move,

  /// Presses what has the focus. A Flutter button does that by itself.
  press,

  /// Shows the controls or brings the focus in, and nothing else:
  /// [KeyAnswer.shows] and [KeyAnswer.enters] say it.
  show,
}

/// What to do for one key.
@immutable
final class KeyAnswer {
  const KeyAnswer(
    this.does, {
    this.amount = 0,
    this.shows,
    this.enters,
    this.move,
  });

  static const none = KeyAnswer(KeyDoes.none);
  static const swallow = KeyAnswer(KeyDoes.swallow);

  final KeyDoes does;
  final int amount;

  /// How much of the controls comes up with it, or stays up. Null leaves them.
  final ChromeMode? shows;

  /// How the focus comes in, where it should.
  final WayIn? enters;
  final StopMove? move;

  /// Whether nobody else gets the key.
  bool get handled => does != KeyDoes.none && does != KeyDoes.press;

  List<Object?> get _fields => [does, amount, shows, enters, move];

  @override
  bool operator ==(Object other) =>
      other is KeyAnswer &&
      other.does == does &&
      other.amount == amount &&
      other.shows == shows &&
      other.enters == enters &&
      other.move == move;

  @override
  int get hashCode => Object.hashAll(_fields);

  @override
  String toString() =>
      '${does.name}($amount, shows: ${shows?.name}, enters: ${enters?.name}, '
      'move: ${move?.name})';
}

/// The player's two tables of keys: the remote's (a TV, and a desktop in "Full
/// screen mode") and the keyboard's, which also counts there for all the keys a
/// remote hasn't got.
///
/// Space and the arrows are the film's only while no button has the focus: then
/// Space presses that button and the arrows move between them. Everything else
/// works wherever the focus is.
abstract final class PlayerShortcuts {
  /// Percent of the volume for one key.
  static const volumeStep = 5;

  /// Seconds for Shift with an arrow, and for Ctrl (on a Mac ⌥) with one.
  static const shortSeek = 5;
  static const longSeek = 60;

  /// Milliseconds for G and H.
  static const delayStep = 50;

  static KeyAnswer of(
    PlayerKey key,
    KeyPhase phase,
    KeyScene scene, {
    KeyMods mods = KeyMods.none,
  }) {
    // Its release counts as much as its press, and both only when the press was
    // the film's.
    if (key == PlayerKey.space && phase != KeyPhase.down) {
      if (!scene.spaceHeld) {
        // A button that Space has pressed would be pressed again.
        return phase == KeyPhase.up ? KeyAnswer.none : KeyAnswer.swallow;
      }
      return phase == KeyPhase.up
          ? _shown(KeyDoes.letGo, scene)
          : const KeyAnswer(KeyDoes.holdOn);
    }
    if (phase == KeyPhase.up) return KeyAnswer.none;
    final answer = scene.onCard && ofCard(key)
        ? _onCard(key, shift: mods.shift)
        : scene.locked
        ? _locked(key, scene)
        : scene.ended
        ? _atTheEnd(key, scene, mods)
        : mods.chord
        ? _chord(key, scene, mods)
        : _plain(key, scene, shift: mods.shift);
    // The first press has done it, also where the focus has come to a button
    // since. What goes on while a key is held is what one can see going on.
    return phase == KeyPhase.down ||
            answer.does == KeyDoes.none ||
            _goesOn(answer.does)
        ? answer
        : KeyAnswer.swallow;
  }

  /// Whether [key] is a card's while that has the focus. All the others are the
  /// film's still.
  static bool ofCard(PlayerKey key) => switch (key) {
    PlayerKey.ok ||
    PlayerKey.space ||
    PlayerKey.tab ||
    PlayerKey.left ||
    PlayerKey.right ||
    PlayerKey.up ||
    PlayerKey.down => true,
    _ => false,
  };

  /// They bring up nothing beside it.
  static KeyAnswer _onCard(PlayerKey key, {required bool shift}) =>
      switch (key) {
        PlayerKey.ok || PlayerKey.space => const KeyAnswer(KeyDoes.press),
        _ => KeyAnswer(KeyDoes.move, move: _way(key, shift: shift).$1),
      };

  /// The film is over: what is left are its card, the window, the next episode
  /// and the film from its start.
  static KeyAnswer _atTheEnd(PlayerKey key, KeyScene scene, KeyMods mods) {
    if (mods.chord) {
      final answer = _chord(key, scene, mods);
      return answer.does == KeyDoes.fullscreen ? answer : KeyAnswer.none;
    }
    return switch (key) {
      PlayerKey.escape ||
      PlayerKey.stop ||
      PlayerKey.next ||
      PlayerKey.n ||
      PlayerKey.f ||
      PlayerKey.f11 => _plain(key, scene, shift: mods.shift),
      PlayerKey.ok || PlayerKey.space || PlayerKey.playPause when scene.small =>
        _plain(key, scene, shift: mods.shift),
      PlayerKey.play when scene.small => _shown(KeyDoes.togglePlayback, scene),
      // Who meant to pause its last second doesn't want all of it again.
      PlayerKey.space || PlayerKey.playPause || PlayerKey.play =>
        scene.justCame
            ? KeyAnswer.swallow
            : const KeyAnswer(KeyDoes.togglePlayback),
      _ when ofCard(key) => const KeyAnswer(KeyDoes.show, enters: WayIn.tab),
      _ => KeyAnswer.none,
    };
  }

  /// The screen is locked against what touches it by accident, so no key of a
  /// keyboard does anything but show the chip. A headset's keys and the system's
  /// go on as ever, and so does Back. Once the film is over there is nothing left
  /// to play, only the next one.
  static KeyAnswer _locked(PlayerKey key, KeyScene scene) => switch (key) {
    PlayerKey.playPause ||
    PlayerKey.play ||
    PlayerKey.pause ||
    PlayerKey.previous ||
    PlayerKey.fastForward ||
    PlayerKey.rewind when scene.ended => KeyAnswer.none,
    PlayerKey.escape ||
    PlayerKey.playPause ||
    PlayerKey.play ||
    PlayerKey.pause ||
    PlayerKey.stop ||
    PlayerKey.next ||
    PlayerKey.previous ||
    PlayerKey.fastForward ||
    PlayerKey.rewind ||
    PlayerKey.volumeUp ||
    PlayerKey.volumeDown ||
    PlayerKey.volumeMute => _plain(key, scene, shift: false),
    PlayerKey.ok || PlayerKey.space when scene.focus == PlayerStop.unlock =>
      const KeyAnswer(KeyDoes.press),
    _ => const KeyAnswer(
      KeyDoes.show,
      shows: ChromeMode.full,
      enters: WayIn.tab,
    ),
  };

  static bool _goesOn(KeyDoes does) => switch (does) {
    KeyDoes.step ||
    KeyDoes.seconds ||
    KeyDoes.volume ||
    KeyDoes.rate ||
    KeyDoes.subtitleDelay ||
    KeyDoes.frameStep ||
    KeyDoes.move => true,
    _ => false,
  };

  static KeyAnswer _chord(PlayerKey key, KeyScene scene, KeyMods mods) {
    final way = switch (key) {
      PlayerKey.left => -1,
      PlayerKey.right => 1,
      _ => 0,
    };
    final far = scene.mac
        ? const KeyMods(alt: true)
        : const KeyMods(control: true);
    if (way != 0 && mods == far && _seeks(scene)) {
      return KeyAnswer(
        KeyDoes.seconds,
        amount: way * longSeek,
        shows: _shownBySeek(scene),
      );
    }
    const macFullscreen = KeyMods(control: true, meta: true);
    if (scene.mac && key == PlayerKey.f && mods == macFullscreen) {
      return const KeyAnswer(KeyDoes.fullscreen);
    }
    return KeyAnswer.none;
  }

  /// Whether the controls are up as far as a remote is concerned. The seek bar
  /// alone has nothing to move in.
  static bool _up(KeyScene scene) => scene.controls == ChromeMode.full;

  /// Whether Left and Right are the film's.
  static bool _seeks(KeyScene scene) => scene.focus == null
      // With the controls up a remote's arrows look for the focus.
      ? !(scene.remote && _up(scene))
      : scene.focus == PlayerStop.seekBar || (scene.remote && !_up(scene));

  /// A remote's seek leaves the controls as they are, and shows the seek bar
  /// where there are none.
  static ChromeMode _shownBySeek(KeyScene scene) =>
      scene.remote && !_up(scene) ? ChromeMode.seekBar : ChromeMode.full;

  /// What plays or pauses brings the controls. On a remote the focus comes with
  /// them, to where the next OK does the same.
  static KeyAnswer _shown(KeyDoes does, KeyScene scene, {int amount = 0}) =>
      KeyAnswer(
        does,
        amount: amount,
        shows: ChromeMode.full,
        enters: scene.remote && (!_up(scene) || scene.focus == null)
            ? WayIn.ok
            : null,
      );

  static KeyAnswer _plain(
    PlayerKey key,
    KeyScene scene, {
    required bool shift,
  }) {
    KeyAnswer shown(KeyDoes does, {int amount = 0}) =>
        _shown(does, scene, amount: amount);
    KeyAnswer seek(int way, {ChromeMode? shows}) => KeyAnswer(
      shift ? KeyDoes.seconds : KeyDoes.step,
      amount: shift ? way * shortSeek : way,
      shows: shows ?? _shownBySeek(scene),
    );

    switch (key) {
      case PlayerKey.ok:
        return _ok(scene, shown(KeyDoes.togglePlayback));
      case PlayerKey.space:
        return scene.focus == null
            ? const KeyAnswer(KeyDoes.hold)
            : _ok(scene, shown(KeyDoes.togglePlayback));
      case PlayerKey.left when _seeks(scene):
        return seek(-1);
      case PlayerKey.right when _seeks(scene):
        return seek(1);
      case PlayerKey.up || PlayerKey.down
          when !scene.remote && scene.focus == null:
        return KeyAnswer(
          KeyDoes.volume,
          amount: key == PlayerKey.up ? volumeStep : -volumeStep,
        );
      case PlayerKey.left ||
          PlayerKey.right ||
          PlayerKey.up ||
          PlayerKey.down ||
          PlayerKey.tab:
        return _move(key, scene, shift: shift);
      case PlayerKey.escape:
        return const KeyAnswer(KeyDoes.back);

      case PlayerKey.playPause || PlayerKey.k:
        return shown(KeyDoes.togglePlayback);
      case PlayerKey.play:
        return shown(KeyDoes.play);
      case PlayerKey.pause:
        return shown(KeyDoes.pause);
      case PlayerKey.stop:
        return const KeyAnswer(KeyDoes.leave);
      case PlayerKey.next || PlayerKey.n:
        return const KeyAnswer(KeyDoes.nextEpisode);
      case PlayerKey.previous || PlayerKey.p:
        return const KeyAnswer(KeyDoes.previousEpisode);
      case PlayerKey.fastForward:
        return seek(1);
      case PlayerKey.rewind:
        return seek(-1);
      case PlayerKey.shoulderLeft || PlayerKey.shoulderRight:
        return shown(
          KeyDoes.step,
          amount: key == PlayerKey.shoulderLeft ? -1 : 1,
        );
      case PlayerKey.j || PlayerKey.l:
        return KeyAnswer(
          KeyDoes.step,
          amount: key == PlayerKey.j ? -1 : 1,
          shows: _shownBySeek(scene),
        );

      case PlayerKey.volumeUp when scene.ownsVolumeKeys:
        return const KeyAnswer(KeyDoes.volume, amount: volumeStep);
      case PlayerKey.volumeDown when scene.ownsVolumeKeys:
        return const KeyAnswer(KeyDoes.volume, amount: -volumeStep);
      case PlayerKey.volumeMute when scene.ownsVolumeKeys:
        return const KeyAnswer(KeyDoes.mute);
      case PlayerKey.volumeUp || PlayerKey.volumeDown || PlayerKey.volumeMute:
        return KeyAnswer.none;
      case PlayerKey.m:
        return const KeyAnswer(KeyDoes.mute);

      case PlayerKey.f || PlayerKey.f11:
        return const KeyAnswer(KeyDoes.fullscreen);
      case PlayerKey.v:
        return const KeyAnswer(KeyDoes.nextSubtitle);
      case PlayerKey.b:
        return const KeyAnswer(KeyDoes.nextAudio);
      case PlayerKey.g:
        return const KeyAnswer(KeyDoes.subtitleDelay, amount: -delayStep);
      case PlayerKey.h:
        return const KeyAnswer(KeyDoes.subtitleDelay, amount: delayStep);
      case PlayerKey.bracketLeft:
        return const KeyAnswer(KeyDoes.rate, amount: -1);
      case PlayerKey.bracketRight:
        return const KeyAnswer(KeyDoes.rate, amount: 1);
      case PlayerKey.equal:
        return const KeyAnswer(KeyDoes.normalRate);
      case PlayerKey.e:
        return const KeyAnswer(KeyDoes.frameStep);
      case PlayerKey.o:
        return const KeyAnswer(KeyDoes.options);
      case PlayerKey.i:
        return const KeyAnswer(KeyDoes.stats);
    }
  }

  static KeyAnswer _ok(KeyScene scene, KeyAnswer toggle) =>
      switch (scene.focus) {
        null || PlayerStop.seekBar => toggle,
        // It took the focus by itself. A press that was on its way to the film
        // still gets there.
        PlayerStop.skip when scene.justCame && !_up(scene) => toggle,
        _ => const KeyAnswer(KeyDoes.press),
      };

  /// How an arrow or Tab moves the focus, and how it brings it in.
  static (StopMove, WayIn) _way(PlayerKey key, {required bool shift}) =>
      switch (key) {
        PlayerKey.left => (StopMove.left, WayIn.upOrDown),
        PlayerKey.right => (StopMove.right, WayIn.upOrDown),
        PlayerKey.up => (StopMove.up, WayIn.upOrDown),
        PlayerKey.down => (StopMove.down, WayIn.upOrDown),
        _ when shift => (StopMove.shiftTab, WayIn.shiftTab),
        _ => (StopMove.tab, WayIn.tab),
      };

  static KeyAnswer _move(PlayerKey key, KeyScene scene, {required bool shift}) {
    final (move, way) = _way(key, shift: shift);
    return scene.focus == null || (scene.remote && !_up(scene))
        ? KeyAnswer(KeyDoes.show, shows: ChromeMode.full, enters: way)
        : KeyAnswer(KeyDoes.move, move: move, shows: ChromeMode.full);
  }
}
