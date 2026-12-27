import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/client/mpv_error.dart';
import 'package:sky_player_mpv/src/client/mpv_event.dart';
import 'package:sky_player_mpv/src/osd_host/mpv_input.dart';
import 'package:sky_player_mpv/src/osd_host/mpv_keys.dart';
import 'package:sky_player_mpv/src/osd_host/viewer_keyboard.dart';
import 'package:sky_player_mpv/testing.dart';

import 'inputs.dart';

void main() {
  late FakeMpvClient mpv;
  late MpvInput input;
  late List<String> got;
  late int closeRequests;

  /// Runs [body] on a clock of its own, with an mpv attached unless told
  /// otherwise. What goes wrong unseen fails the test too.
  void run(
    void Function(FakeAsync async) body, {
    ViewerKeyboard? keyboard,
    bool attached = true,
  }) {
    fakeAsync((async) {
      mpv = FakeMpvClient();
      input = MpvInput(keyboard ?? KnownLayouts('en_US.UTF-8'));
      got = [];
      closeRequests = 0;
      input.input.listen((input) => got.add(words(input)));
      input.closeRequests.listen((_) => closeRequests++);
      if (attached) input.attach(mpv);
      async.elapse(Duration.zero);
      body(async);
    });
  }

  void key(
    String state,
    String name, [
    String text = '',
    Map<String, Object>? place,
  ]) => mpv.emit(told(state, name, text: text, place: place));

  void pointer(int x, int y, {bool hover = true}) =>
      mpv.change('mouse-pos', place(x, y, hover: hover));

  void leave() => mpv.emit(told('p--', 'MOUSE_LEAVE', binding: 'sky-leave'));

  void close(String state) =>
      mpv.emit(told(state, 'CLOSE_WIN', binding: 'sky-close'));

  group('the section', () {
    test('the section binds every key to one message', () {
      run(attached: false, (async) {
        mpv.clientName = 'player';
        input.attach(mpv);
        async.elapse(Duration.zero);

        expect(mpv.commands, [
          [
            'define-section',
            'sky_input',
            r'''
ANY_UNICODE nonscalable script-binding player/sky-key
UNMAPPED nonscalable script-binding player/sky-key ${=mouse-pos}
CLOSE_WIN script-binding player/sky-close
MOUSE_MOVE ignore
MOUSE_ENTER ignore
MOUSE_LEAVE script-binding player/sky-leave
''',
            'force',
          ],
          [
            'enable-section',
            'sky_input',
            'allow-hide-cursor+allow-vo-dragging',
          ],
        ]);
        expect(mpv.observed, {'mouse-pos'});
      });
    });

    test('it is turned on once mpv knows it', () {
      run(attached: false, (async) {
        final letGo = mpv.hold('define-section');
        input.attach(mpv);
        async.elapse(Duration.zero);
        expect(mpv.commandNames, ['define-section']);

        letGo();
        async.elapse(Duration.zero);
        expect(mpv.commandNames, ['define-section', 'enable-section']);
      });
    });
  });

  group('keys', () {
    test('a down and an up become phases', () {
      run((async) {
        key('d--', 'RIGHT');
        key('r--', 'RIGHT');
        key('r--', 'RIGHT');
        key('u--', 'RIGHT');
        async.elapse(Duration.zero);
        expect(got, ['down RIGHT', 'repeat RIGHT', 'repeat RIGHT', 'up RIGHT']);
      });
    });

    test('a press becomes down then up', () {
      run((async) {
        key('p--', 'PLAYPAUSE');
        async.elapse(Duration.zero);
        expect(got, ['down PLAYPAUSE', 'up PLAYPAUSE']);
      });
    });

    test('a key mpv calls off is let go', () {
      run((async) {
        key('d--', 'RIGHT');
        key('u-c', 'RIGHT');
        async.elapse(Duration.zero);
        expect(got, ['down RIGHT', 'up RIGHT']);
      });
    });

    test('a key types its text when it goes down and when it repeats', () {
      run((async) {
        key('d--', 'a', 'a');
        key('r--', 'a', 'a');
        key('u--', 'a', 'a');
        key('p--', 'SPACE', ' ');
        key('p--', 'SHARP', '#');
        async.elapse(Duration.zero);
        expect(got, [
          'down a "a"',
          'repeat a "a"',
          'up a',
          'down SPACE " "',
          'up SPACE',
          'down SHARP "#"',
          'up SHARP',
        ]);
      });
    });

    test('Shift+f arrives as F and matches the fullscreen key', () {
      run((async) {
        key('p--', 'F', 'F');
        async.elapse(Duration.zero);
        expect(got, ['down F "F"', 'up F']);
        expect(MpvKeys.matches('F', MpvKeys.fullscreen), isTrue);
      });
    });

    test('a letter of another script has the name of its key', () {
      run((async) {
        key('d--', 'а', 'а');
        key('r--', 'а', 'а');
        key('u--', 'а', 'а');
        key('p--', 'А', 'А');
        // Ctrl is as good with it as anywhere, and a full stop is no letter.
        key('p--', 'Ctrl+с');
        key('p--', '.', '.');
        async.elapse(Duration.zero);
        expect(got, [
          'down f "а"',
          'repeat f "а"',
          'up f',
          'down F "А"',
          'up F',
          'down Ctrl+c',
          'up Ctrl+c',
          'down . "."',
          'up .',
        ]);
      });
    });

    test('a Latin letter has its own name, wherever it is', () {
      // é is on the 2 of a French keyboard, z on the Y of a German one.
      const keyboard = FakeKeyboard('', usKeys: {'é': '2', 'z': 'y', 'ü': '['});
      run(keyboard: keyboard, (async) {
        for (final letter in ['é', 'z', 'ü']) {
          key('p--', letter, letter);
        }
        async.elapse(Duration.zero);
        expect(got, [
          'down é "é"',
          'up é',
          'down z "z"',
          'up z',
          'down ü "ü"',
          'up ü',
        ]);
      });
    });

    test('text of another script arrives whole', () {
      run((async) {
        for (final character in ['日', '本', '😀', '€']) {
          key('p--', character, character);
        }
        async.elapse(Duration.zero);
        expect(got, [
          'down 日 "日"',
          'up 日',
          'down 本 "本"',
          'up 本',
          'down 😀 "😀"',
          'up 😀',
          'down € "€"',
          'up €',
        ]);
      });
    });

    test('a key that types several characters types them all', () {
      // On Windows mpv tells only the last one. This is Shift+6 in Hindi.
      const hindi = FakeKeyboard(
        '',
        wholeTexts: {'र': 'त्र'},
        usKeys: {'र': 'j'},
      );
      run(keyboard: hindi, (async) {
        key('d--', 'र', 'र');
        key('r--', 'र', 'र');
        key('u--', 'र', 'र');
        async.elapse(Duration.zero);
        // The J has the letter alone.
        expect(got, ['down त्र "त्र"', 'repeat त्र "त्र"', 'up त्र']);
      });
    });

    test('and it has the name of its own key', () {
      // The B of an Arabic keyboard types what G and H type.
      const both = '\u0644\u0627';
      const arabic = FakeKeyboard(
        '',
        wholeTexts: {'\u0627': both},
        usKeys: {'\u0627': 'h', '\u0644': 'g', both: 'b'},
      );
      run(keyboard: arabic, (async) {
        key('p--', '\u0627', '\u0627');
        key('p--', 'Ctrl+\u0627');
        async.elapse(Duration.zero);
        expect(got, ['down b "$both"', 'up b', 'down Ctrl+b', 'up Ctrl+b']);
      });
    });

    test('a keypad digit types its digit', () {
      run((async) {
        for (final name in ['KP0', 'KP9', 'KP_DEC', 'KP_ADD', 'KP_DIVIDE']) {
          key('d--', name);
        }
        key('u--', 'KP_DIVIDE');
        // With a modifier it is a shortcut, and without NumLock an arrow.
        key('d--', 'Ctrl+KP1');
        key('d--', 'KP_LEFT');
        async.elapse(Duration.zero);
        expect(got, [
          'down KP0 "0"',
          'down KP9 "9"',
          'down KP_DEC "."',
          'down KP_ADD "+"',
          'down KP_DIVIDE "/"',
          'up KP_DIVIDE',
          'down Ctrl+KP1',
          'down KP_LEFT',
        ]);
      });
    });

    test('the close message is not a key', () {
      run((async) {
        close('p--');
        async.elapse(Duration.zero);
        expect(closeRequests, 1);

        close('d--');
        close('r--');
        close('u--');
        async.elapse(Duration.zero);
        expect(closeRequests, 2);
        expect(got, isEmpty);
      });
    });

    test('a message with more to say than today counts too', () {
      run((async) {
        mpv.emit(
          const MpvClientMessage([
            'key-binding',
            'sky-key',
            'p--',
            'ENTER',
            '',
            '1.000000',
            '',
            'new',
          ]),
        );
        async.elapse(Duration.zero);
        expect(got, ['down ENTER', 'up ENTER']);
      });
    });

    test('messages for others do not count', () {
      run((async) {
        mpv
          ..emit(const MpvClientMessage([]))
          ..emit(const MpvClientMessage(['key-binding']))
          ..emit(const MpvClientMessage(['sky-key', 'p--', 'a', 'a']))
          ..emit(
            const MpvClientMessage([
              'key-binding',
              'other',
              'p--',
              'a',
              'a',
              '1.000000',
              '',
            ]),
          )
          ..emit(const MpvFileLoaded())
          ..observeProperty('touch-pos')
          ..change('touch-pos', place(1, 1));
        async.elapse(Duration.zero);
        expect(got, isEmpty);
        expect(closeRequests, 0);
      });
    });
  });

  group('the mouse', () {
    test('buttons and the wheel arrive by their names', () {
      run((async) {
        pointer(40, 30);
        key('dm-', 'MBTN_LEFT', '', place(40, 30));
        key('um-', 'MBTN_LEFT', '', place(40, 30));
        key('dm-', 'MBTN_LEFT', '', place(40, 30));
        key('p--', 'MBTN_LEFT_DBL', '', place(40, 30));
        key('um-', 'MBTN_LEFT', '', place(40, 30));
        key('pm-', 'WHEEL_UP', '', place(40, 30));
        async.elapse(Duration.zero);
        expect(got, [
          'move 40,30',
          'down MBTN_LEFT',
          'up MBTN_LEFT',
          'down MBTN_LEFT',
          'down MBTN_LEFT_DBL',
          'up MBTN_LEFT_DBL',
          'up MBTN_LEFT',
          'down WHEEL_UP',
          'up WHEEL_UP',
        ]);
      });
    });

    test(
      'pointer moves come at most sixty a second and the last one always',
      () {
        run((async) {
          final times = <Duration>[];
          input.input.listen((_) => times.add(async.elapsed));
          for (var x = 1; x <= 2000; x++) {
            pointer(x, 5);
            async.elapse(const Duration(milliseconds: 1));
          }
          expect(got.first, 'move 1,5');
          expect(times.length, greaterThan(100));
          for (var i = 60; i < times.length; i++) {
            expect(
              times[i] - times[i - 60],
              greaterThanOrEqualTo(const Duration(seconds: 1)),
            );
          }

          async.elapse(const Duration(milliseconds: 17));
          expect(got.last, 'move 2000,5');

          // Nothing runs while nothing happens.
          async.elapse(const Duration(milliseconds: 17));
          expect(async.nonPeriodicTimerCount, 0);
          expect(async.periodicTimerCount, 0);
        });
      },
    );

    test('a move after a rest arrives at once', () {
      run((async) {
        pointer(1, 1);
        async.elapse(Duration.zero);
        pointer(2, 2);
        async.elapse(const Duration(seconds: 1));
        pointer(3, 3);
        async.elapse(Duration.zero);
        expect(got, ['move 1,1', 'move 2,2', 'move 3,3']);
        async.elapse(const Duration(seconds: 1));
        expect(got, hasLength(3));
      });
    });

    test('leaving sends one leave', () {
      run((async) {
        pointer(1, 1);
        async.elapse(Duration.zero);
        // This one waits its turn, and has none after the leave.
        pointer(2, 2);
        async.elapse(Duration.zero);
        leave();
        async.elapse(const Duration(seconds: 1));
        expect(got, ['move 1,1', 'leave']);
        pointer(2, 2, hover: false);
        async.elapse(const Duration(seconds: 1));
        expect(got, hasLength(2));

        // It comes back where it was last seen.
        pointer(1, 1);
        async.elapse(const Duration(seconds: 1));
        pointer(1, 1, hover: false);
        async.elapse(const Duration(seconds: 1));
        expect(got, ['move 1,1', 'leave', 'move 1,1', 'leave']);
      });
    });

    test('a pointer that was never here does not leave', () {
      run((async) {
        pointer(0, 0, hover: false);
        leave();
        async.elapse(const Duration(seconds: 1));
        expect(got, isEmpty);
      });
    });

    test('a click counts where it was made', () {
      run((async) {
        pointer(1, 1);
        async.elapse(Duration.zero);
        // It waits its turn, and is out of date before it comes.
        pointer(2, 2);
        async.elapse(Duration.zero);
        // mpv tells of a click before it tells of the move that led to it.
        async.elapse(const Duration(milliseconds: 10));
        key('dm-', 'MBTN_LEFT', '', place(300, 50));
        pointer(300, 50);
        async.elapse(Duration.zero);
        expect(got, ['move 1,1', 'move 300,50', 'down MBTN_LEFT']);

        // From there it is a whole pause to the next move.
        pointer(301, 50);
        async.elapse(const Duration(milliseconds: 16));
        expect(got, hasLength(3));
        async.elapse(const Duration(milliseconds: 1));
        expect(got.last, 'move 301,50');
      });
    });

    test('a button that comes without its place counts where the pointer '
        'was', () {
      run((async) {
        pointer(1, 1);
        async.elapse(Duration.zero);
        key('dm-', 'MBTN_LEFT');
        mpv.emit(
          const MpvClientMessage([
            'key-binding',
            'sky-key',
            'um-',
            'MBTN_LEFT',
            '',
            '1.000000',
            '(unavailable)',
          ]),
        );
        async.elapse(const Duration(seconds: 1));
        expect(got, ['move 1,1', 'down MBTN_LEFT', 'up MBTN_LEFT']);
      });
    });

    test('the wheel lets no move through before its turn', () {
      run((async) {
        pointer(1, 1);
        async.elapse(const Duration(milliseconds: 5));
        key('pm-', 'WHEEL_UP', '', place(1, 1));
        pointer(2, 2);
        async.elapse(const Duration(milliseconds: 5));
        expect(got, ['move 1,1', 'down WHEEL_UP', 'up WHEEL_UP']);
        async.elapse(const Duration(milliseconds: 7));
        expect(got.last, 'move 2,2');
      });
    });

    test('a key of the keyboard does not move the pointer', () {
      run((async) {
        key('d--', 'ENTER', '', place(7, 7));
        async.elapse(const Duration(seconds: 1));
        expect(got, ['down ENTER']);
      });
    });

    test('a drag goes on outside the window, and the leave follows it', () {
      run((async) {
        pointer(1, 1);
        key('dm-', 'MBTN_LEFT', '', place(1, 1));
        async.elapse(const Duration(seconds: 1));
        leave();
        pointer(-20, 9, hover: false);
        async.elapse(const Duration(seconds: 1));
        expect(got, ['move 1,1', 'down MBTN_LEFT', 'move -20,9']);

        key('um-', 'MBTN_LEFT', '', place(-30, 9, hover: false));
        pointer(-40, 9, hover: false);
        async.elapse(const Duration(seconds: 1));
        expect(got.skip(3), ['move -30,9', 'up MBTN_LEFT', 'leave']);
      });
    });

    test('a tap with a finger, which never hovers, is a click', () {
      run((async) {
        key('dm-', 'MBTN_LEFT', '', place(80, 60, hover: false));
        pointer(80, 60, hover: false);
        async.elapse(const Duration(seconds: 1));
        key('um-', 'MBTN_LEFT', '', place(80, 60, hover: false));
        async.elapse(const Duration(seconds: 1));
        expect(got, ['move 80,60', 'down MBTN_LEFT', 'up MBTN_LEFT', 'leave']);
      });
    });
  });

  group('what is down', () {
    test('a key that is held goes up when mpv is given up', () {
      run((async) {
        key('d--', 'RIGHT');
        key('r--', 'RIGHT');
        async.elapse(Duration.zero);
        input.detach();
        async.elapse(Duration.zero);
        expect(got, ['down RIGHT', 'repeat RIGHT', 'up RIGHT']);

        // Once is enough, and what the next mpv says of it is nothing.
        mpv = FakeMpvClient();
        input.attach(mpv);
        key('r--', 'RIGHT');
        key('u--', 'RIGHT');
        async.elapse(Duration.zero);
        input.detach();
        async.elapse(Duration.zero);
        expect(got, hasLength(3));
      });
    });

    test('a button mpv calls off goes up after a leave, so nothing is '
        'clicked', () {
      run((async) {
        pointer(1, 1);
        key('dm-', 'MBTN_LEFT', '', place(1, 1));
        async.elapse(Duration.zero);
        // Another button goes down meanwhile, or a key.
        key('umc', 'MBTN_LEFT', '', place(9, 9));
        key('d--', 'SPACE', ' ');
        async.elapse(const Duration(seconds: 1));
        expect(got, [
          'move 1,1',
          'down MBTN_LEFT',
          'move 9,9',
          'leave',
          'up MBTN_LEFT',
          'move 9,9',
          'down SPACE " "',
        ]);
      });
    });

    test('a finger that mpv calls off does not come back', () {
      run((async) {
        key('dm-', 'MBTN_LEFT', '', place(80, 60, hover: false));
        key('umc', 'MBTN_LEFT', '', place(80, 60, hover: false));
        async.elapse(const Duration(seconds: 1));
        expect(got, ['move 80,60', 'down MBTN_LEFT', 'leave', 'up MBTN_LEFT']);
      });
    });

    test("letGo ends it without a click, and mpv's own up for it counts no "
        'more', () {
      run((async) {
        pointer(1, 1);
        key('dm-', 'MBTN_LEFT', '', place(1, 1));
        async.elapse(Duration.zero);
        // It waits its turn.
        pointer(2, 2);
        async.elapse(Duration.zero);
        input.letGo();
        async.elapse(Duration.zero);
        expect(got.skip(2), ['leave', 'up MBTN_LEFT', 'move 2,2']);

        // Windows holds it back until the window has been dragged.
        key('um-', 'MBTN_LEFT', '', place(2, 2));
        async.elapse(const Duration(seconds: 1));
        expect(got, hasLength(5));

        key('dm-', 'MBTN_LEFT', '', place(2, 2));
        key('um-', 'MBTN_LEFT', '', place(2, 2));
        async.elapse(const Duration(seconds: 1));
        expect(got.skip(5), ['down MBTN_LEFT', 'up MBTN_LEFT']);
      });
    });

    test('letGo is nothing while nothing is down', () {
      run((async) {
        pointer(1, 1);
        async.elapse(Duration.zero);
        key('p--', 'ENTER');
        async.elapse(Duration.zero);
        input.letGo();
        async.elapse(const Duration(seconds: 1));
        expect(got, ['move 1,1', 'down ENTER', 'up ENTER']);
      });
    });

    test('a step of the wheel does not end a drag', () {
      run((async) {
        key('dm-', 'MBTN_LEFT', '', place(1, 1));
        key('pm-', 'WHEEL_UP', '', place(1, 1));
        async.elapse(const Duration(seconds: 1));
        pointer(-20, 9, hover: false);
        async.elapse(const Duration(seconds: 1));
        key('um-', 'MBTN_LEFT', '', place(-20, 9, hover: false));
        async.elapse(const Duration(seconds: 1));
        expect(got, [
          'move 1,1',
          'down MBTN_LEFT',
          'down WHEEL_UP',
          'up WHEEL_UP',
          'move -20,9',
          'up MBTN_LEFT',
          'leave',
        ]);
      });
    });

    test('Shift while a small letter is still down types no capital', () {
      run((async) {
        // A quick McD on Wayland, where mpv has the c go down again as `C`.
        key('d--', 'M', 'M');
        key('u--', 'M', 'M');
        key('d--', 'c', 'c');
        key('u-c', 'c', 'c');
        key('d--', 'C', 'C');
        key('r--', 'C', 'C');
        key('u-c', 'C', 'C');
        key('d--', 'D', 'D');
        key('u--', 'D', 'D');
        async.elapse(Duration.zero);
        expect(got, [
          'down M "M"',
          'up M',
          'down c "c"',
          'up c',
          'down D "D"',
          'up D',
        ]);
      });
    });

    test('nor does Ctrl paste because a v is still down', () {
      run((async) {
        mpv.properties['clipboard/text'] = 'x';
        key('d--', 'v', 'v');
        key('u-c', 'v', 'v');
        key('d--', 'Ctrl+v');
        key('u--', 'Ctrl+v');
        async.elapse(Duration.zero);
        expect(got, ['down v "v"', 'up v']);

        // The same with Shift, right after a paste.
        got.clear();
        key('d--', 'Ctrl+v');
        key('u-c', 'Ctrl+v');
        key('d--', 'Ctrl+V');
        key('u--', 'Ctrl+V');
        async.elapse(Duration.zero);
        expect(got, ['paste "x"']);
      });
    });

    test('a capital that is typed counts, whatever was called off before', () {
      run((async) {
        for (final (state, name) in [('d--', 'a'), ('dm-', 'MBTN_LEFT')]) {
          got.clear();
          key('d--', 'c', 'c');
          key('u-c', 'c', 'c');
          key(state, name);
          key(state.replaceFirst('d', 'u'), name);
          key('d--', 'C', 'C');
          key('u--', 'C', 'C');
          async.elapse(Duration.zero);
          expect(got, [
            'down c "c"',
            'up c',
            'down $name',
            'up $name',
            'down C "C"',
            'up C',
          ]);
        }
      });
    });

    test('an arrow goes on with the modifier that joins it', () {
      run((async) {
        key('d--', 'LEFT');
        key('u-c', 'LEFT');
        key('d--', 'Shift+LEFT');
        key('r--', 'Shift+LEFT');
        async.elapse(Duration.zero);
        expect(got, [
          'down LEFT',
          'up LEFT',
          'down Shift+LEFT',
          'repeat Shift+LEFT',
        ]);
      });
    });
  });

  group('pasting', () {
    test('Ctrl+v sends the clipboard as OsdPaste and no key', () {
      run((async) {
        mpv.properties['clipboard/text'] = 'Hollow Peak';
        key('d--', 'Ctrl+v');
        key('r--', 'Ctrl+v');
        key('u--', 'Ctrl+v');
        async.elapse(Duration.zero);
        expect(got, ['paste "Hollow Peak"']);
        expect(mpv.requests.skip(2), [
          'command update-clipboard',
          'get clipboard/text',
        ]);
        expect(mpv.commands.last, ['update-clipboard', 'text', 200]);
      });
    });

    test('so do the other shortcuts for it', () {
      run((async) {
        mpv.properties['clipboard/text'] = 'x';
        // Shift+Insert, with Caps Lock, and on a Russian and a Hebrew layout.
        final shortcuts = ['Shift+INS', 'Ctrl+V', 'Ctrl+м', 'Ctrl+\u05D4'];
        for (final shortcut in shortcuts) {
          got.clear();
          key('p--', shortcut);
          async.elapse(Duration.zero);
          expect(got, ['paste "x"'], reason: shortcut);
        }

        got.clear();
        key('p--', 'Ctrl+c');
        key('p--', 'INS');
        key('p--', 'v', 'v');
        async.elapse(Duration.zero);
        expect(got, [
          'down Ctrl+c',
          'up Ctrl+c',
          'down INS',
          'up INS',
          'down v "v"',
          'up v',
        ]);
      });
    });

    test('an empty clipboard pastes nothing', () {
      run((async) {
        key('p--', 'Ctrl+v');
        async.elapse(Duration.zero);
        mpv.properties['clipboard/text'] = '';
        key('p--', 'Ctrl+v');
        async.elapse(Duration.zero);
        expect(got, isEmpty);
      });
    });

    test('what waited behind a paste that never comes is dropped', () {
      run((async) {
        mpv.hold('clipboard/text');
        pointer(1, 1);
        async.elapse(Duration.zero);
        key('d--', 'Ctrl+v');
        key('u-c', 'Ctrl+v');
        key('d--', 'a', 'a');
        leave();
        async.elapse(Duration.zero);
        input.detach();
        async.elapse(const Duration(seconds: 1));
        // The leave too was still to come. Nothing goes up that never went
        // down.
        expect(got, ['move 1,1', 'leave']);
      });
    });

    test('a clipboard that is slow to change is read all the same', () {
      run((async) {
        // mpv says so too when the same text is pasted twice on Wayland.
        mpv.errors['update-clipboard'] = MpvError.command;
        mpv.properties['clipboard/text'] = 'x';
        key('p--', 'Ctrl+v');
        async.elapse(Duration.zero);
        expect(got, ['paste "x"']);
      });
    });

    test('what comes while the clipboard is read stays behind the paste', () {
      run((async) {
        final letGo = mpv.hold('clipboard/text');
        mpv.properties['clipboard/text'] = 'x';
        key('p--', 'Ctrl+v');
        key('p--', 'ENTER');
        key('p--', 'Ctrl+v');
        key('p--', 'a', 'a');
        close('p--');
        async.elapse(const Duration(seconds: 1));
        expect(got, isEmpty);
        expect(closeRequests, 1);

        letGo();
        async.elapse(Duration.zero);
        expect(got, [
          'paste "x"',
          'down ENTER',
          'up ENTER',
          'paste "x"',
          'down a "a"',
          'up a',
        ]);

        key('p--', 'b', 'b');
        async.elapse(Duration.zero);
        expect(got.skip(6), ['down b "b"', 'up b']);
      });
    });
  });

  group('typing', () {
    test('input methods are on only while the viewer types', () {
      run((async) {
        expect(mpv.sets, isEmpty);
        unawaited(input.setTextInput(true));
        async.elapse(Duration.zero);
        unawaited(input.setTextInput(false));
        async.elapse(Duration.zero);
        expect(mpv.sets, [('input-ime', true), ('input-ime', false)]);
      });
    });

    test('of several calls the last one counts, whatever mpv does with the '
        'order', () {
      run((async) {
        final letGo = mpv.hold('input-ime');
        for (final active in [true, false, true, false]) {
          unawaited(input.setTextInput(active));
        }
        async.elapse(Duration.zero);
        expect(mpv.sets, [('input-ime', true)]);

        letGo();
        async.elapse(Duration.zero);
        expect(mpv.sets, [('input-ime', true), ('input-ime', false)]);
      });
    });

    test('the letter after a dead key types both as one, and goes on as '
        'that', () {
      run(keyboard: german, (async) {
        unawaited(input.setTextInput(true));
        key('d--', '´', '´');
        key('r--', '´', '´');
        key('u--', '´', '´');
        async.elapse(Duration.zero);
        expect(got, isEmpty);

        key('d--', 'e', 'e');
        key('r--', 'e', 'e');
        async.elapse(Duration.zero);
        // Also when the text field goes meanwhile.
        unawaited(input.setTextInput(false));
        key('u--', 'e', 'e');
        key('p--', 'e', 'e');
        async.elapse(Duration.zero);
        expect(got, [
          'down e "é"',
          'repeat e "é"',
          'up e',
          'down e "e"',
          'up e',
        ]);
      });
    });

    test('an accent joins a letter by its text, not by its place', () {
      const greek = FakeKeyboard('΄', usKeys: {'ω': 'v'});
      run(keyboard: greek, (async) {
        unawaited(input.setTextInput(true));
        key('p--', '΄', '΄');
        key('p--', 'ω', 'ω');
        async.elapse(Duration.zero);
        expect(got, ['down v "ώ"', 'up v']);
      });
    });

    test('an accent waits while the viewer clicks', () {
      run(keyboard: german, (async) {
        unawaited(input.setTextInput(true));
        key('p--', '´', '´');
        key('dm-', 'MBTN_LEFT');
        key('um-', 'MBTN_LEFT');
        key('p--', 'e', 'e');
        async.elapse(Duration.zero);
        expect(got, ['down MBTN_LEFT', 'up MBTN_LEFT', 'down e "é"', 'up e']);
      });
    });

    test('an accent is a key like any other while nobody types', () {
      run(keyboard: german, (async) {
        key('p--', '´', '´');
        async.elapse(Duration.zero);
        expect(got, ['down ´ "´"', 'up ´']);
      });
    });

    test('an accent that waits goes with the text field, and with mpv', () {
      run(keyboard: german, (async) {
        unawaited(input.setTextInput(true));
        key('p--', '´', '´');
        async.elapse(Duration.zero);
        unawaited(input.setTextInput(false));
        unawaited(input.setTextInput(true));
        key('p--', 'e', 'e');
        async.elapse(Duration.zero);
        expect(got, ['down e "e"', 'up e']);

        key('p--', '´', '´');
        async.elapse(Duration.zero);
        mpv = FakeMpvClient();
        input.attach(mpv);
        key('p--', 'a', 'a');
        async.elapse(Duration.zero);
        expect(got.skip(2), ['down a "a"', 'up a']);
      });
    });

    test('a waiting accent is typed before a paste', () {
      run(keyboard: german, (async) {
        mpv.properties['clipboard/text'] = 'x';
        unawaited(input.setTextInput(true));
        key('p--', '´', '´');
        key('p--', 'Ctrl+v');
        async.elapse(Duration.zero);
        expect(got, ['down ´ "´"', 'up ´', 'paste "x"']);
      });
    });
  });

  group('one mpv after another', () {
    test('calls without an mpv are kept for the next one', () {
      run(attached: false, (async) {
        var ended = false;
        unawaited(input.setTextInput(true).then((_) => ended = true));
        async.elapse(Duration.zero);
        expect(ended, isTrue);

        input.attach(mpv);
        async.elapse(Duration.zero);
        expect(mpv.sets, [('input-ime', true)]);
      });
    });

    test('a new mpv gets all the old one had', () {
      run((async) {
        unawaited(input.setTextInput(true));
        async.elapse(Duration.zero);
        final old = mpv..emit(const MpvShutdown());
        async.elapse(Duration.zero);

        mpv = FakeMpvClient();
        input.attach(mpv);
        async.elapse(Duration.zero);
        expect(mpv.commands, old.commands);
        expect(mpv.observed, old.observed);
        expect(mpv.sets, [('input-ime', true)]);

        key('p--', 'a', 'a');
        async.elapse(Duration.zero);
        expect(got, ['down a "a"', 'up a']);
      });
    });

    test('an old mpv has nothing more to say, and is asked nothing', () {
      run(attached: false, (async) {
        final letGo = mpv.hold('define-section');
        input.attach(mpv);
        async.elapse(Duration.zero);

        final next = FakeMpvClient();
        input.attach(next);
        letGo();
        key('p--', 'a', 'a');
        close('p--');
        async.elapse(Duration.zero);
        expect(mpv.commandNames, ['define-section']);
        expect(next.commandNames, ['define-section', 'enable-section']);
        expect(got, isEmpty);
        expect(closeRequests, 0);
      });
    });

    test('an mpv that hangs holds nothing up', () {
      run((async) {
        mpv
          ..hold('input-ime')
          ..properties['clipboard/text'] = 'old';
        final letGo = mpv.hold('clipboard/text');
        var ended = false;
        unawaited(input.setTextInput(true).then((_) => ended = true));
        pointer(1, 1);
        async.elapse(Duration.zero);
        pointer(2, 2);
        async.elapse(Duration.zero);
        key('p--', 'Ctrl+v');
        key('p--', 'ENTER');
        async.elapse(Duration.zero);
        expect(ended, isFalse);

        input.detach();
        async.elapse(Duration.zero);
        expect(ended, isTrue);
        expect(got, ['move 1,1', 'leave']);
        expect(async.nonPeriodicTimerCount, 0);

        mpv = FakeMpvClient()..properties['clipboard/text'] = 'new';
        input.attach(mpv);
        key('p--', 'a', 'a');
        key('p--', 'Ctrl+v');
        // The old one wakes up. It counts no longer.
        letGo();
        async.elapse(Duration.zero);
        expect(mpv.sets, [('input-ime', true)]);
        expect(got.skip(2), ['down a "a"', 'up a', 'paste "new"']);
      });
    });

    test('nothing mpv refuses reaches the app', () {
      run(attached: false, (async) {
        for (final name in [
          'define-section',
          'enable-section',
          'input-ime',
          'update-clipboard',
          'clipboard/text',
        ]) {
          mpv.errors[name] = MpvError.generic;
        }
        input.attach(mpv);
        var ended = false;
        unawaited(input.setTextInput(true).then((_) => ended = true));
        key('p--', 'Ctrl+v');
        async.elapse(Duration.zero);
        expect(ended, isTrue);
        expect(got, isEmpty);
      });
    });

    test('an mpv that has gone already is no reason to fail', () {
      run(attached: false, (async) {
        unawaited(mpv.destroy());
        input.attach(mpv);
        async.elapse(Duration.zero);
        var ended = false;
        unawaited(input.setTextInput(true).then((_) => ended = true));
        async.elapse(Duration.zero);
        expect(ended, isTrue);
      });
    });

    test('mpv goes in the middle of it all', () {
      run((async) {
        mpv
          ..hold('input-ime')
          ..hold('update-clipboard');
        unawaited(input.setTextInput(true));
        key('dm-', 'MBTN_LEFT', '', place(1, 1));
        key('p--', 'Ctrl+v');
        async.elapse(Duration.zero);
        mpv.emit(const MpvShutdown());
        async.elapse(const Duration(seconds: 1));
        expect(got, ['move 1,1', 'down MBTN_LEFT', 'leave', 'up MBTN_LEFT']);

        mpv = FakeMpvClient();
        input.attach(mpv);
        pointer(5, 5, hover: false);
        async.elapse(const Duration(seconds: 1));
        expect(got, hasLength(4));
      });
    });

    test('dispose ends both streams', () {
      run((async) {
        var ended = 0;
        input.input.listen(null, onDone: () => ended++);
        input.closeRequests.listen(null, onDone: () => ended++);
        pointer(1, 1);
        async.elapse(Duration.zero);
        unawaited(input.dispose());
        key('p--', 'a', 'a');
        async.elapse(Duration.zero);
        expect(ended, 2);
        expect(got, ['move 1,1', 'leave']);
        expect(async.nonPeriodicTimerCount, 0);
      });
    });
  });
}
