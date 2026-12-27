// The player's two tables of keys, row by row: the remote's and the keyboard's.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/presentation/view_models/player_shortcuts.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

const _full = ChromeMode.full;
const _hidden = ChromeMode.hidden;
const _alone = ChromeMode.seekBar;

// A TV: with nothing on the screen, with the seek bar alone, and with the
// controls and the focus on one of them.
const _film = KeyScene(remote: true, controls: _hidden);
const _bar = KeyScene(remote: true, controls: _alone);
KeyScene _on(PlayerStop stop) => KeyScene(remote: true, focus: stop);

// A keyboard: with the controls hidden or up, and with the focus on a button.
const _desk = KeyScene(remote: false, controls: _hidden);
const _deskUp = KeyScene(remote: false);
KeyScene _deskOn(PlayerStop stop) => KeyScene(remote: false, focus: stop);

const _shift = KeyMods(shift: true);
const _control = KeyMods(control: true);
const _alt = KeyMods(alt: true);

KeyAnswer _down(PlayerKey key, KeyScene scene, [KeyMods mods = KeyMods.none]) =>
    PlayerShortcuts.of(key, KeyPhase.down, scene, mods: mods);
KeyAnswer _held(PlayerKey key, KeyScene scene, [KeyMods mods = KeyMods.none]) =>
    PlayerShortcuts.of(key, KeyPhase.repeat, scene, mods: mods);
KeyAnswer _up(PlayerKey key, KeyScene scene) =>
    PlayerShortcuts.of(key, KeyPhase.up, scene);

KeyAnswer _step(int amount, ChromeMode shows) =>
    KeyAnswer(KeyDoes.step, amount: amount, shows: shows);

/// The keys that play a film, also from its start once it is over.
const _playsAtTheEnd = [PlayerKey.space, PlayerKey.playPause, PlayerKey.play];

void main() {
  group('a remote, with the controls hidden:', () {
    test('OK and Play/Pause play or pause and show them', () {
      const toggles = KeyAnswer(
        KeyDoes.togglePlayback,
        shows: _full,
        enters: WayIn.ok,
      );
      for (final scene in [_film, _bar]) {
        expect(_down(PlayerKey.ok, scene), toggles);
        expect(_down(PlayerKey.playPause, scene), toggles);
        expect(
          _down(PlayerKey.play, scene),
          const KeyAnswer(KeyDoes.play, shows: _full, enters: WayIn.ok),
        );
        expect(
          _down(PlayerKey.pause, scene),
          const KeyAnswer(KeyDoes.pause, shows: _full, enters: WayIn.ok),
        );
      }
    });

    test('Left and Right seek with the seek bar alone, also held', () {
      for (final scene in [_film, _bar]) {
        for (final press in [_down, _held]) {
          expect(press(PlayerKey.left, scene), _step(-1, _alone));
          expect(press(PlayerKey.right, scene), _step(1, _alone));
          expect(press(PlayerKey.rewind, scene), _step(-1, _alone));
          expect(press(PlayerKey.fastForward, scene), _step(1, _alone));
        }
      }
    });

    test('Up and Down show them and nothing else', () {
      const shows = KeyAnswer(
        KeyDoes.show,
        shows: _full,
        enters: WayIn.upOrDown,
      );
      for (final scene in [_film, _bar]) {
        expect(_down(PlayerKey.up, scene), shows);
        expect(_down(PlayerKey.down, scene), shows);
      }
    });

    test('the shoulder buttons seek and show all of them', () {
      const back = KeyAnswer(
        KeyDoes.step,
        amount: -1,
        shows: _full,
        enters: WayIn.ok,
      );
      expect(_down(PlayerKey.shoulderLeft, _film), back);
      expect(_down(PlayerKey.shoulderRight, _film).amount, 1);
    });

    test('the volume is the system\'s', () {
      for (final key in [
        PlayerKey.volumeUp,
        PlayerKey.volumeDown,
        PlayerKey.volumeMute,
      ]) {
        expect(_down(key, _film), KeyAnswer.none);
      }
    });
  });

  group('a remote, with the controls up:', () {
    final button = _on(PlayerStop.options);
    final bar = _on(PlayerStop.seekBar);

    test('the arrows move, but Left and Right seek on the seek bar', () {
      for (final (key, move) in const [
        (PlayerKey.left, StopMove.left),
        (PlayerKey.right, StopMove.right),
        (PlayerKey.up, StopMove.up),
        (PlayerKey.down, StopMove.down),
      ]) {
        final moves = KeyAnswer(KeyDoes.move, move: move, shows: _full);
        expect(_down(key, button), moves);
        expect(_held(key, button), moves);
      }
      expect(_down(PlayerKey.left, bar), _step(-1, _full));
      expect(_held(PlayerKey.right, bar), _step(1, _full));
      expect(_down(PlayerKey.up, bar).move, StopMove.up);
    });

    test('OK presses the button, and on the seek bar plays or pauses', () {
      expect(_down(PlayerKey.ok, button), const KeyAnswer(KeyDoes.press));
      expect(_down(PlayerKey.ok, button).handled, isFalse);
      expect(
        _down(PlayerKey.ok, bar),
        const KeyAnswer(KeyDoes.togglePlayback, shows: _full),
      );
    });

    test('a held OK presses nothing a second time', () {
      for (final scene in [button, bar, _film]) {
        expect(_held(PlayerKey.ok, scene), KeyAnswer.swallow);
      }
    });

    test('the media keys work wherever the focus is, and leave it there', () {
      expect(
        _down(PlayerKey.playPause, button),
        const KeyAnswer(KeyDoes.togglePlayback, shows: _full),
      );
      expect(_down(PlayerKey.fastForward, button), _step(1, _full));
      expect(_down(PlayerKey.rewind, button), _step(-1, _full));
    });
  });

  group('the skip chip that has the focus with the controls hidden', () {
    KeyScene chip({required bool justCame}) => KeyScene(
      remote: true,
      controls: _hidden,
      focus: PlayerStop.skip,
      justCame: justCame,
    );

    test('is pressed by OK, but not by one that was on its way', () {
      expect(
        _down(PlayerKey.ok, chip(justCame: false)),
        const KeyAnswer(KeyDoes.press),
      );
      expect(
        _down(PlayerKey.ok, chip(justCame: true)),
        const KeyAnswer(KeyDoes.togglePlayback, shows: _full, enters: WayIn.ok),
      );
      expect(_held(PlayerKey.ok, chip(justCame: false)), KeyAnswer.swallow);
    });

    test('leaves the arrows to the film', () {
      expect(_down(PlayerKey.right, chip(justCame: false)), _step(1, _alone));
      expect(_down(PlayerKey.up, chip(justCame: false)).enters, WayIn.upOrDown);
    });
  });

  group('a keyboard, with the focus on nothing:', () {
    test('Space waits for its release, and K plays or pauses', () {
      for (final scene in [_desk, _deskUp]) {
        expect(_down(PlayerKey.space, scene), const KeyAnswer(KeyDoes.hold));
        for (final key in [PlayerKey.k, PlayerKey.playPause, PlayerKey.ok]) {
          expect(
            _down(key, scene),
            const KeyAnswer(KeyDoes.togglePlayback, shows: _full),
          );
        }
      }
      const waits = KeyScene(remote: false, spaceHeld: true);
      expect(_held(PlayerKey.space, waits), const KeyAnswer(KeyDoes.holdOn));
      expect(
        _up(PlayerKey.space, waits),
        const KeyAnswer(KeyDoes.letGo, shows: _full),
      );
      expect(
        _up(PlayerKey.space, _desk),
        KeyAnswer.none,
        reason: 'its press was a button\'s',
      );
      expect(
        _held(PlayerKey.space, _deskOn(PlayerStop.options)),
        KeyAnswer.swallow,
        reason: 'which it presses once',
      );
    });

    test('the arrows, J and L seek a step, with Shift 5 s', () {
      expect(_down(PlayerKey.left, _desk), _step(-1, _full));
      expect(_held(PlayerKey.right, _desk), _step(1, _full));
      expect(_down(PlayerKey.j, _desk), _step(-1, _full));
      expect(_held(PlayerKey.l, _desk), _step(1, _full));
      expect(
        _down(PlayerKey.right, _desk, _shift),
        const KeyAnswer(KeyDoes.seconds, amount: 5, shows: _full),
      );
    });

    test('Ctrl with an arrow seeks a minute, on a Mac Option does', () {
      const minute = KeyAnswer(KeyDoes.seconds, amount: -60, shows: _full);
      const mac = KeyScene(remote: false, mac: true);
      expect(_down(PlayerKey.left, _desk, _control), minute);
      expect(_down(PlayerKey.left, mac, _alt), minute);
      expect(_down(PlayerKey.left, _desk, _alt), KeyAnswer.none);
      expect(_down(PlayerKey.left, mac, _control), KeyAnswer.none);
    });

    test('Up and Down change the volume, M mutes', () {
      expect(
        _held(PlayerKey.up, _desk),
        const KeyAnswer(KeyDoes.volume, amount: 5),
      );
      expect(_down(PlayerKey.down, _desk).amount, -5);
      expect(_down(PlayerKey.m, _desk), const KeyAnswer(KeyDoes.mute));
    });

    test('the volume keys are the app\'s where it has them', () {
      const own = KeyScene(remote: false, ownsVolumeKeys: true);
      expect(
        _down(PlayerKey.volumeUp, own),
        const KeyAnswer(KeyDoes.volume, amount: 5),
      );
      expect(_down(PlayerKey.volumeDown, own).amount, -5);
      expect(_down(PlayerKey.volumeMute, own).does, KeyDoes.mute);
      expect(_down(PlayerKey.volumeUp, _desk), KeyAnswer.none);
    });

    test('the rest, each once however long it is held', () {
      for (final (key, does) in const [
        (PlayerKey.f, KeyDoes.fullscreen),
        (PlayerKey.f11, KeyDoes.fullscreen),
        (PlayerKey.escape, KeyDoes.back),
        (PlayerKey.stop, KeyDoes.leave),
        (PlayerKey.n, KeyDoes.nextEpisode),
        (PlayerKey.next, KeyDoes.nextEpisode),
        (PlayerKey.p, KeyDoes.previousEpisode),
        (PlayerKey.previous, KeyDoes.previousEpisode),
        (PlayerKey.v, KeyDoes.nextSubtitle),
        (PlayerKey.b, KeyDoes.nextAudio),
        (PlayerKey.equal, KeyDoes.normalRate),
        (PlayerKey.o, KeyDoes.options),
        (PlayerKey.i, KeyDoes.stats),
      ]) {
        for (final scene in [_desk, _deskOn(PlayerStop.options), _film]) {
          expect(_down(key, scene), KeyAnswer(does), reason: key.name);
          expect(_held(key, scene), KeyAnswer.swallow, reason: key.name);
        }
      }
    });

    test('and those that go on', () {
      for (final (key, does, amount) in const [
        (PlayerKey.g, KeyDoes.subtitleDelay, -50),
        (PlayerKey.h, KeyDoes.subtitleDelay, 50),
        (PlayerKey.bracketLeft, KeyDoes.rate, -1),
        (PlayerKey.bracketRight, KeyDoes.rate, 1),
        (PlayerKey.e, KeyDoes.frameStep, 0),
      ]) {
        final answer = KeyAnswer(does, amount: amount);
        expect(_down(key, _desk), answer, reason: key.name);
        expect(_held(key, _desk), answer, reason: key.name);
      }
    });

    test('Tab brings the focus in', () {
      expect(
        _down(PlayerKey.tab, _desk),
        const KeyAnswer(KeyDoes.show, shows: _full, enters: WayIn.tab),
      );
      expect(_down(PlayerKey.tab, _deskUp, _shift).enters, WayIn.shiftTab);
    });

    test('a shortcut of the system stays one', () {
      for (final key in PlayerKey.values) {
        expect(
          _down(key, _desk, const KeyMods(meta: true)),
          KeyAnswer.none,
          reason: key.name,
        );
      }
      const macs = KeyMods(control: true, meta: true);
      const mac = KeyScene(remote: false, mac: true);
      expect(_down(PlayerKey.f, mac, macs).does, KeyDoes.fullscreen);
      expect(_down(PlayerKey.f, _desk, macs), KeyAnswer.none);
    });
  });

  group('a keyboard, with the focus on a button:', () {
    final button = _deskOn(PlayerStop.options);

    test('the arrows move, Space and Enter press it', () {
      expect(_down(PlayerKey.left, button).move, StopMove.left);
      expect(_down(PlayerKey.up, button).move, StopMove.up);
      expect(_down(PlayerKey.tab, button).move, StopMove.tab);
      expect(_down(PlayerKey.tab, button, _shift).move, StopMove.shiftTab);
      expect(_down(PlayerKey.space, button), const KeyAnswer(KeyDoes.press));
      expect(_down(PlayerKey.ok, button), const KeyAnswer(KeyDoes.press));
      expect(_down(PlayerKey.left, button, _control), KeyAnswer.none);
    });

    test('the letters go on working', () {
      expect(_down(PlayerKey.k, button).does, KeyDoes.togglePlayback);
      expect(_down(PlayerKey.j, button), _step(-1, _full));
      expect(_down(PlayerKey.m, button).does, KeyDoes.mute);
    });
  });

  test(
    '"Full screen mode": a remote\'s arrows, and the keyboard\'s letters',
    () {
      expect(_down(PlayerKey.left, _film), _step(-1, _alone));
      expect(_down(PlayerKey.up, _film).does, KeyDoes.show);
      expect(_down(PlayerKey.space, _film), const KeyAnswer(KeyDoes.hold));
      expect(_down(PlayerKey.f, _film).does, KeyDoes.fullscreen);
      expect(_down(PlayerKey.left, _film, _shift).amount, -5);
      expect(_down(PlayerKey.left, _film, _control).amount, -60);
      expect(_down(PlayerKey.l, _film), _step(1, _alone));
    },
  );

  group('on a locked screen', () {
    const locked = KeyScene(remote: false, controls: _hidden, locked: true);
    const shows = KeyAnswer(KeyDoes.show, shows: _full, enters: WayIn.tab);

    test('a keyboard does nothing but show the chip', () {
      for (final key in [
        PlayerKey.space,
        PlayerKey.ok,
        PlayerKey.tab,
        PlayerKey.left,
        PlayerKey.up,
        PlayerKey.k,
        PlayerKey.l,
        PlayerKey.m,
        PlayerKey.f,
        PlayerKey.o,
        PlayerKey.n,
      ]) {
        expect(_down(key, locked), shows, reason: '$key');
      }
      expect(_down(PlayerKey.right, locked, _control), shows);
    });

    test('a headset, the volume and Back go on as ever', () {
      const open = KeyScene(remote: false, controls: _hidden);
      for (final key in [
        PlayerKey.playPause,
        PlayerKey.play,
        PlayerKey.pause,
        PlayerKey.next,
        PlayerKey.previous,
        PlayerKey.stop,
        PlayerKey.volumeUp,
        PlayerKey.escape,
      ]) {
        expect(_down(key, locked), _down(key, open), reason: '$key');
      }
    });

    test('OK presses the chip that has the focus', () {
      const chip = KeyScene(
        remote: false,
        locked: true,
        focus: PlayerStop.unlock,
      );
      expect(_down(PlayerKey.ok, chip).does, KeyDoes.press);
      expect(_down(PlayerKey.space, chip).does, KeyDoes.press);
    });
  });

  test('on a locked screen whose film is over there is only the next one', () {
    const over = KeyScene(remote: false, locked: true, ended: true);
    for (final key in [
      PlayerKey.playPause,
      PlayerKey.play,
      PlayerKey.pause,
      PlayerKey.previous,
      PlayerKey.fastForward,
      PlayerKey.rewind,
    ]) {
      expect(_down(key, over), KeyAnswer.none, reason: '$key');
    }
    expect(_down(PlayerKey.next, over).does, KeyDoes.nextEpisode);
    expect(_down(PlayerKey.escape, over).does, KeyDoes.back);
    for (final key in [PlayerKey.n, PlayerKey.tab, PlayerKey.right]) {
      expect(
        _down(key, over),
        const KeyAnswer(KeyDoes.show, shows: _full, enters: WayIn.tab),
        reason: '$key',
      );
    }
  });

  group('once the film is over', () {
    test('no key does anything to it but go on to the next one or start it '
        'over, on any device', () {
      for (final remote in [false, true]) {
        final over = KeyScene(remote: remote, ended: true);
        for (final key in PlayerKey.values) {
          final answer = _down(key, over);
          expect(
            answer.does,
            isIn([
              KeyDoes.none,
              KeyDoes.show,
              KeyDoes.back,
              KeyDoes.leave,
              KeyDoes.fullscreen,
              if (key == PlayerKey.next || key == PlayerKey.n)
                KeyDoes.nextEpisode,
              if (_playsAtTheEnd.contains(key)) KeyDoes.togglePlayback,
            ]),
            reason: '$key',
          );
          expect(answer.shows, isNull, reason: '$key brings no controls up');
        }
      }
    });

    test('Space and Play start it over, but not as it ends', () {
      for (final remote in [false, true]) {
        for (final key in _playsAtTheEnd) {
          expect(
            _down(key, KeyScene(remote: remote, ended: true)),
            const KeyAnswer(KeyDoes.togglePlayback),
            reason: '$key',
          );
          expect(
            _down(key, KeyScene(remote: remote, ended: true, justCame: true)),
            KeyAnswer.swallow,
            reason: '$key was meant for its last second',
          );
        }
      }
    });

    test('Back and full screen are still there, and Tab goes to its card', () {
      const over = KeyScene(remote: false, ended: true);
      expect(_down(PlayerKey.escape, over).does, KeyDoes.back);
      expect(_down(PlayerKey.f, over).does, KeyDoes.fullscreen);
      expect(_down(PlayerKey.stop, over).does, KeyDoes.leave);
      expect(
        _down(PlayerKey.tab, over),
        const KeyAnswer(KeyDoes.show, enters: WayIn.tab),
      );
    });
  });

  test('a window too small for the card of the end has a Play button, and the '
      'keys that play press it', () {
    for (final remote in [false, true]) {
      final over = KeyScene(remote: remote, ended: true, small: true);
      for (final key in PlayerKey.values) {
        final does = _down(key, over).does;
        switch (key) {
          case PlayerKey.ok || PlayerKey.playPause || PlayerKey.play:
            expect(does, KeyDoes.togglePlayback, reason: '$key');
          case PlayerKey.space:
            expect(does, KeyDoes.hold);
          case _:
            expect(
              does,
              _down(key, KeyScene(remote: remote, ended: true)).does,
              reason: '$key',
            );
        }
      }
      final onPlay = KeyScene(
        remote: remote,
        ended: true,
        small: true,
        focus: PlayerStop.playPause,
      );
      expect(_down(PlayerKey.ok, onPlay).does, KeyDoes.press);
    }
  });

  test(
    'a card that has the focus takes what moves and presses, and the film the '
    'rest',
    () {
      for (final remote in [false, true]) {
        for (final ended in [false, true]) {
          final card = KeyScene(remote: remote, onCard: true, ended: ended);
          final film = KeyScene(remote: remote, ended: ended);
          for (final key in PlayerKey.values) {
            final expected = switch (key) {
              PlayerKey.ok || PlayerKey.space => const KeyAnswer(KeyDoes.press),
              PlayerKey.up => const KeyAnswer(KeyDoes.move, move: StopMove.up),
              PlayerKey.down => const KeyAnswer(
                KeyDoes.move,
                move: StopMove.down,
              ),
              PlayerKey.left => const KeyAnswer(
                KeyDoes.move,
                move: StopMove.left,
              ),
              PlayerKey.right => const KeyAnswer(
                KeyDoes.move,
                move: StopMove.right,
              ),
              PlayerKey.tab => const KeyAnswer(
                KeyDoes.move,
                move: StopMove.tab,
              ),
              _ => _down(key, film),
            };
            expect(_down(key, card), expected, reason: '$key');
          }
        }
      }
    },
  );

  test('a key comes down to the same from Flutter and from mpv', () {
    for (final (key, name) in const [
      (LogicalKeyboardKey.enter, 'ENTER'),
      (LogicalKeyboardKey.numpadEnter, 'KP_ENTER'),
      (LogicalKeyboardKey.space, 'SPACE'),
      (LogicalKeyboardKey.arrowLeft, 'LEFT'),
      (LogicalKeyboardKey.arrowRight, 'RIGHT'),
      (LogicalKeyboardKey.arrowUp, 'UP'),
      (LogicalKeyboardKey.arrowDown, 'DOWN'),
      (LogicalKeyboardKey.tab, 'TAB'),
      (LogicalKeyboardKey.escape, 'ESC'),
      (LogicalKeyboardKey.mediaPlayPause, 'PLAYPAUSE'),
      (LogicalKeyboardKey.mediaTrackNext, 'NEXT'),
      (LogicalKeyboardKey.mediaTrackPrevious, 'PREV'),
      (LogicalKeyboardKey.mediaFastForward, 'FORWARD'),
      (LogicalKeyboardKey.mediaRewind, 'REWIND'),
      (LogicalKeyboardKey.audioVolumeUp, 'VOLUME_UP'),
      (LogicalKeyboardKey.audioVolumeMute, 'MUTE'),
      (LogicalKeyboardKey.keyK, 'k'),
      (LogicalKeyboardKey.bracketLeft, '['),
      (LogicalKeyboardKey.equal, '='),
      (LogicalKeyboardKey.f11, 'F11'),
    ]) {
      final flutter = PlayerKey.flutter(key);
      expect(flutter, isNotNull, reason: name);
      expect(PlayerKey.mpv(name), (key: flutter, mods: KeyMods.none));
    }
    expect(PlayerKey.mpv('Shift+LEFT'), (key: PlayerKey.left, mods: _shift));
    expect(PlayerKey.mpv('Ctrl+LEFT'), (key: PlayerKey.left, mods: _control));
    expect(PlayerKey.mpv('K'), (key: PlayerKey.k, mods: _shift));
    expect(PlayerKey.mpv('Ctrl+Meta+f'), (
      key: PlayerKey.f,
      mods: const KeyMods(control: true, meta: true),
    ));
    for (final other in ['q', '+', 'Shift++', 'Shift+', '', 'Hyper+k']) {
      expect(PlayerKey.mpv(other), isNull, reason: other);
    }
    expect(PlayerKey.flutter(LogicalKeyboardKey.gameButtonB), isNull);
    expect(PlayerKey.flutter(LogicalKeyboardKey.goBack), isNull);
  });
}
