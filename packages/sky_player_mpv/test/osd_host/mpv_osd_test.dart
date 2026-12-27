import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_mpv/src/client/mpv_error.dart';
import 'package:sky_player_mpv/src/client/mpv_event.dart';
import 'package:sky_player_mpv/src/osd_host/mpv_osd.dart';
import 'package:sky_player_mpv/src/osd_host/viewer_keyboard.dart';
import 'package:sky_player_mpv/testing.dart';

import 'inputs.dart';

void main() {
  late FakeMpvClient mpv;
  late MpvOsd osd;

  /// Has mpv say how large its window is, in the words a real one uses.
  void resize(int width, int height, {int margin = 0}) =>
      mpv.change('osd-dimensions', {
        'w': width,
        'h': height,
        'par': width == 0 ? 0.0 : 1.0,
        'aspect': width == 0 ? 0.0 : width / height,
        'mt': margin,
        'mb': margin,
        'ml': 0,
        'mr': 0,
      });

  /// Runs [body] on a clock of its own, with an mpv whose window is 1280 by 720
  /// unless told otherwise. What goes wrong unseen fails the test too.
  void run(
    void Function(FakeAsync async) body, {
    ViewerKeyboard keyboard = const FakeKeyboard(''),
    bool attached = true,
    bool visible = true,
  }) {
    fakeAsync((async) {
      mpv = FakeMpvClient();
      osd = MpvOsd(
        keyboard,
        placePicture: ({required left, required right}) async {},
      );
      resize(0, 0);
      if (attached) osd.attach(mpv);
      async.elapse(Duration.zero);
      if (visible) resize(1280, 720);
      async.elapse(Duration.zero);
      body(async);
    });
  }

  /// What mpv was told to draw, in order: the layer, the text and the size it
  /// is for. A cleared layer is `-1`.
  List<String> drawn([FakeMpvClient? by]) => [
    for (final command in (by ?? mpv).commands)
      if (command case ['osd-overlay', final Map<String, Object?> args])
        args['data'] == ''
            ? '-${args['id']}'
            : '${args['id']} ${args['data']} '
                  '${args['res_x']}x${args['res_y']}',
  ];

  group('drawing', () {
    test('a draw becomes one osd-overlay call with named arguments', () {
      run((async) {
        unawaited(osd.draw(2, r'{\an7}Hollow Peak'));
        async.elapse(Duration.zero);
        expect(mpv.commands.last, [
          'osd-overlay',
          {
            'id': 2,
            'format': 'ass-events',
            'data': r'{\an7}Hollow Peak',
            'res_x': 1280,
            'res_y': 720,
            'z': 2,
            'hidden': false,
          },
        ]);
        expect(drawn(), hasLength(1));
      });
    });

    // mpv makes a renderer with fonts of its own for each layer, and `none` would
    // end it: the controls would cost that again each time they come back.
    test('an empty draw hides the layer, and keeps its renderer', () {
      run((async) {
        unawaited(osd.draw(2, 'a'));
        async.elapse(Duration.zero);
        unawaited(osd.draw(2, ''));
        async.elapse(Duration.zero);
        expect(mpv.commands.last, [
          'osd-overlay',
          {
            'id': 2,
            'format': 'ass-events',
            'data': '',
            'res_x': 1280,
            'res_y': 720,
            'z': 2,
            'hidden': true,
          },
        ]);

        // What isn't there needs no clearing.
        unawaited(osd.draw(2, ''));
        unawaited(osd.draw(3, ''));
        async.elapse(Duration.zero);
        expect(drawn(), ['2 a 1280x720', '-2']);
      });
    });

    test('draws before the size is known wait for it', () {
      run(visible: false, (async) {
        unawaited(osd.draw(1, 'a'));
        unawaited(osd.draw(1, 'b'));
        unawaited(osd.draw(2, 'c'));
        unawaited(osd.draw(3, 'd'));
        unawaited(osd.draw(3, ''));
        async.elapse(const Duration(seconds: 1));
        expect(drawn(), isEmpty);

        resize(1280, 720);
        async.elapse(Duration.zero);
        expect(drawn(), ['1 b 1280x720', '2 c 1280x720']);
      });
    });

    test('at a new size mpv keeps the old picture until a new one comes', () {
      run((async) {
        unawaited(osd.draw(1, 'a'));
        unawaited(osd.draw(5, 'b'));
        async.elapse(Duration.zero);
        resize(1920, 1080);
        async.elapse(Duration.zero);
        // Drawn anew, the old text would stand in the wrong place.
        expect(drawn(), ['1 a 1280x720', '5 b 1280x720']);

        // The same text is another picture there.
        unawaited(osd.draw(1, 'a'));
        async.elapse(Duration.zero);
        expect(drawn().skip(2), ['1 a 1920x1080']);
      });
    });

    test('only the last waiting draw of a layer is sent', () {
      run((async) {
        final letGo = mpv.hold('osd-overlay');
        unawaited(osd.draw(1, 'a'));
        unawaited(osd.draw(1, 'b'));
        unawaited(osd.draw(1, 'c'));
        unawaited(osd.draw(2, 'other'));
        async.elapse(Duration.zero);
        expect(drawn(), ['1 a 1280x720', '2 other 1280x720']);

        letGo();
        async.elapse(Duration.zero);
        expect(drawn(), ['1 a 1280x720', '2 other 1280x720', '1 c 1280x720']);
      });
    });

    test('a draw that waits keeps the size it was made for', () {
      run((async) {
        final letGo = mpv.hold('osd-overlay');
        unawaited(osd.draw(1, 'a'));
        unawaited(osd.draw(1, 'b'));
        async.elapse(Duration.zero);
        resize(1920, 1080);
        async.elapse(Duration.zero);
        letGo();
        async.elapse(Duration.zero);
        expect(drawn(), ['1 a 1280x720', '1 b 1280x720']);
      });
    });

    test('a draw ends when mpv has it or a newer one, however many follow', () {
      run((async) {
        // mpv takes 10 ms for each, and a new one comes every millisecond.
        final ended = <int, Duration>{};
        final asked = <int, Duration>{};
        var letGo = mpv.hold('osd-overlay');
        for (var i = 0; i < 100; i++) {
          asked[i] = async.elapsed;
          unawaited(osd.draw(1, '$i').then((_) => ended[i] = async.elapsed));
          async.elapse(const Duration(milliseconds: 1));
          if (i % 10 == 9) {
            letGo();
            letGo = mpv.hold('osd-overlay');
          }
        }
        letGo();
        async.elapse(const Duration(seconds: 1));
        expect(ended, hasLength(100));
        for (final MapEntry(key: i, value: end) in ended.entries) {
          expect(
            end - asked[i]!,
            lessThanOrEqualTo(const Duration(milliseconds: 21)),
            reason: 'the draw $i',
          );
        }
        // None was sent that was old by then.
        expect(drawn(), hasLength(11));
        expect(drawn().last, '1 99 1280x720');
      });
    });

    test('a layer that is cleared while a draw is on its way ends clear', () {
      run((async) {
        final letGo = mpv.hold('osd-overlay');
        unawaited(osd.draw(1, 'a'));
        unawaited(osd.draw(1, ''));
        letGo();
        async.elapse(Duration.zero);
        expect(drawn(), ['1 a 1280x720', '-1']);
      });
    });

    test('a listener that draws at the first size has its draw sent once', () {
      run(visible: false, (async) {
        unawaited(osd.draw(1, 'for nothing'));
        unawaited(osd.draw(2, 'still'));
        osd.size.addListener(
          () => osd.draw(1, 'for ${osd.size.value.width.toInt()}'),
        );
        resize(800, 600);
        async.elapse(Duration.zero);
        expect(drawn(), ['1 for 800 800x600', '2 still 800x600']);
      });
    });

    test('the same text again is not sent again', () {
      run((async) {
        unawaited(osd.draw(1, 'a'));
        async.elapse(Duration.zero);
        unawaited(osd.draw(1, 'a'));
        async.elapse(Duration.zero);
        expect(drawn(), ['1 a 1280x720']);
      });
    });

    test('a draw mpv refuses ends, and is no obstacle to the next', () {
      run((async) {
        mpv.errors['osd-overlay'] = MpvError.command;
        var ended = false;
        unawaited(osd.draw(1, 'a').then((_) => ended = true));
        async.elapse(const Duration(seconds: 1));
        expect(ended, isTrue);
        expect(drawn(), ['1 a 1280x720']);

        mpv.errors.clear();
        unawaited(osd.draw(1, 'b'));
        async.elapse(Duration.zero);
        expect(drawn(), ['1 a 1280x720', '1 b 1280x720']);
      });
    });

    test('a layer may have any number', () {
      run((async) {
        const far = 1 << 40;
        unawaited(osd.draw(far, 'a'));
        unawaited(osd.draw(-far, 'b'));
        unawaited(osd.draw(-3, 'c'));
        async.elapse(Duration.zero);
        final places = [
          for (final command in mpv.commands)
            if (command case ['osd-overlay', {'id': final id, 'z': final z}])
              (id, z),
        ];
        // mpv refuses a place of more than 32 bits.
        expect(places, [(far, 0x7FFFFFFF), (-far, -0x80000000), (-3, -3)]);
      });
    });

    test('a window that is hidden keeps its size, and what is drawn meanwhile '
        'shows when it comes back', () {
      run((async) {
        unawaited(osd.draw(1, 'a'));
        async.elapse(Duration.zero);
        resize(0, 0);
        async.elapse(Duration.zero);
        expect(osd.size.value, const Size(1280, 720));

        unawaited(osd.draw(1, 'b'));
        async.elapse(Duration.zero);
        resize(1280, 720);
        async.elapse(Duration.zero);
        expect(drawn(), ['1 a 1280x720', '1 b 1280x720']);
      });
    });
  });

  group('the window', () {
    test('its size and scale are told', () {
      run(visible: false, (async) {
        expect(osd.size.value, Size.zero);
        expect(osd.scale.value, 1);

        final told = <Object>[];
        osd.size.addListener(() => told.add(osd.size.value));
        osd.scale.addListener(() => told.add(osd.scale.value));
        mpv.change('display-hidpi-scale', 2);
        async.elapse(Duration.zero);
        resize(1280, 720);
        async.elapse(Duration.zero);
        // The film's black bars are no new size.
        resize(1280, 720, margin: 140);
        async.elapse(Duration.zero);
        mpv.change('display-hidpi-scale', 1.5);
        async.elapse(Duration.zero);
        // Without a window they say nothing.
        mpv.change('display-hidpi-scale', null);
        resize(0, 0);
        // The engine asks for these: the size of the film, and a number.
        mpv
          ..observeProperty('video-params')
          ..observeProperty('speed')
          ..change('video-params', {'w': 1920, 'h': 800})
          ..change('speed', 3);
        async.elapse(Duration.zero);
        expect(told, [2.0, const Size(1280, 720), 1.5]);
      });
    });

    test('pointer hiding maps null, zero and a time', () {
      run((async) {
        for (final after in [
          null,
          Duration.zero,
          const Duration(milliseconds: 2500),
          // mpv takes no more than half a minute.
          const Duration(minutes: 2),
        ]) {
          unawaited(osd.setPointerAutoHide(after));
          async.elapse(Duration.zero);
        }
        expect(mpv.sets, [
          ('cursor-autohide', 'no'),
          ('cursor-autohide', 'always'),
          ('cursor-autohide', 2500),
          ('cursor-autohide', 30000),
        ]);
      });
    });

    test('its keys, pointer and close button arrive, and accents too', () {
      run(keyboard: german, (async) {
        final got = <String>[];
        var closeRequests = 0;
        osd.input.listen((input) => got.add(words(input)));
        osd.closeRequests.listen((_) => closeRequests++);
        unawaited(osd.setTextInput(true));
        mpv.change('mouse-pos', place(3, 4));
        async.elapse(Duration.zero);
        mpv
          ..emit(told('p--', '´', text: '´'))
          ..emit(told('p--', 'e', text: 'e'))
          ..emit(told('p--', 'CLOSE_WIN', binding: 'sky-close'));
        async.elapse(Duration.zero);
        expect(got, ['move 3,4', 'down e "é"', 'up e']);
        expect(closeRequests, 1);
        expect(mpv.sets, [('input-ime', true)]);
      });
    });
  });

  group('the controls that are drawn on it', () {
    late List<String> got;

    /// Shows a seek bar from 100 to 300, and a button below it.
    void show(FakeAsync async) {
      got = [];
      OsdSurface(
        osd,
        const FakeOsdTextMeasurer(),
        onEvent: (event) => got.add(switch (event) {
          OsdPress(:final id) => 'press $id',
          OsdDrag(:final id) => 'drag $id',
          OsdRelease(:final id) => 'release $id',
          OsdPressCancel(:final id) => 'cancel $id',
          OsdClick(:final id) => 'click $id',
          OsdMove(:final id) => 'move on $id',
          OsdWheel(:final name) => name,
          _ => '',
        }),
      ).show(
        1,
        const OsdScene([
          OsdSeekBar(
            Rect.fromLTWH(100, 200, 200, 24),
            id: 'seek',
            height: 4,
            color: Color(0xFFFFFFFF),
            bufferedColor: Color(0xFFFFFFFF),
            trackColor: Color(0xFFFFFFFF),
          ),
          OsdBox(
            Rect.fromLTWH(100, 300, 50, 50),
            id: 'play',
            fill: Color(0xFFFFFFFF),
          ),
        ]),
      );
      async.elapse(const Duration(seconds: 1));
    }

    /// What the viewer did since the last look, without coming and going.
    List<String> news(FakeAsync async) {
      async.elapse(const Duration(seconds: 1));
      final news = got.where((event) => event.isNotEmpty).toList();
      got.clear();
      return news;
    }

    void button(String state, int x, int y) =>
        mpv.emit(told(state, 'MBTN_LEFT', place: place(x, y)));

    void pointer(int x, int y) => mpv.change('mouse-pos', place(x, y));

    test('a seek bar that is held is let go when mpv is lost', () {
      run((async) {
        show(async);
        button('dm-', 150, 212);
        pointer(200, 212);
        expect(news(async), ['move on seek', 'press seek', 'drag seek']);

        mpv.emit(const MpvShutdown());
        expect(news(async), ['release seek']);

        mpv = FakeMpvClient();
        resize(1280, 720);
        osd.attach(mpv);
        pointer(250, 212);
        expect(news(async), ['move on seek']);
      });
    });

    test('a press the system takes over is no click, but the next one is', () {
      run((async) {
        show(async);
        button('dm-', 120, 320);
        async.elapse(Duration.zero);
        osd.letGo();
        button('um-', 120, 320);
        expect(news(async), [
          'move on play',
          'press play',
          'release play',
          'move on play',
        ]);

        button('dm-', 120, 320);
        button('um-', 120, 320);
        expect(news(async), ['press play', 'release play', 'click play']);
      });
    });

    test('nor is one that mpv calls off for another button', () {
      run((async) {
        show(async);
        button('dm-', 120, 320);
        button('umc', 120, 320);
        mpv.emit(told('dm-', 'MBTN_RIGHT', place: place(120, 320)));
        expect(news(async), [
          'move on play',
          'press play',
          'release play',
          'move on play',
          'press play',
        ]);
      });
    });
  });

  group('one mpv after another', () {
    test('calls without an mpv are kept for the next one', () {
      run(attached: false, (async) {
        var ended = 0;
        for (final call in [
          osd.draw(1, 'a'),
          osd.setPointerAutoHide(Duration.zero),
          osd.setTextInput(true),
        ]) {
          unawaited(call.then((_) => ended++));
        }
        async.elapse(Duration.zero);
        expect(ended, 3);

        osd.attach(mpv);
        async.elapse(Duration.zero);
        expect(drawn(), ['1 a 1280x720']);
        expect(
          mpv.sets,
          unorderedEquals([('cursor-autohide', 'always'), ('input-ime', true)]),
        );
      });
    });

    test('a new mpv gets all the old one had at once', () {
      run((async) {
        unawaited(osd.draw(1, 'a'));
        unawaited(osd.draw(2, 'b'));
        unawaited(osd.setPointerAutoHide(const Duration(seconds: 1)));
        unawaited(osd.setTextInput(true));
        async.elapse(Duration.zero);
        final old = mpv..emit(const MpvShutdown());
        async.elapse(Duration.zero);
        unawaited(osd.draw(2, ''));
        unawaited(osd.draw(3, 'c'));
        async.elapse(Duration.zero);
        expect(drawn(old), ['1 a 1280x720', '2 b 1280x720']);

        mpv = FakeMpvClient();
        resize(0, 0);
        osd.attach(mpv);
        async.elapse(Duration.zero);
        expect(mpv.observed, {
          'mouse-pos',
          'osd-dimensions',
          'display-hidpi-scale',
        });
        expect(
          mpv.commandNames,
          containsAll(<String>['define-section', 'enable-section']),
        );
        expect(mpv.sets, unorderedEquals(old.sets));
        // Its window may have another size. mpv fits the pictures to it until
        // new ones are drawn.
        expect(drawn(), ['1 a 1280x720', '3 c 1280x720']);
        expect(osd.size.value, const Size(1280, 720));

        resize(800, 600);
        async.elapse(Duration.zero);
        expect(osd.size.value, const Size(800, 600));
        expect(drawn(), hasLength(2));
      });
    });

    test('a new window of the same size gets everything too', () {
      run((async) {
        unawaited(osd.draw(1, 'a'));
        async.elapse(Duration.zero);

        mpv = FakeMpvClient();
        resize(1280, 720);
        osd.attach(mpv);
        async.elapse(Duration.zero);
        expect(drawn(), ['1 a 1280x720']);
      });
    });

    test('an mpv that hangs holds nothing up', () {
      run((async) {
        final letGo = mpv.hold('osd-overlay');
        mpv
          ..hold('cursor-autohide')
          ..hold('input-ime');
        var ended = 0;
        unawaited(osd.draw(1, 'a').then((_) => ended++));
        unawaited(osd.draw(1, 'b').then((_) => ended++));
        unawaited(osd.setPointerAutoHide(null).then((_) => ended++));
        unawaited(osd.setTextInput(true).then((_) => ended++));
        async.elapse(Duration.zero);
        expect(ended, 0);

        osd.detach();
        async.elapse(Duration.zero);
        expect(ended, 4);

        final old = mpv;
        mpv = FakeMpvClient();
        resize(800, 600);
        osd.attach(mpv);
        async.elapse(Duration.zero);
        expect(drawn(), ['1 b 1280x720']);

        // The old one wakes up. It counts no longer.
        unawaited(osd.draw(1, 'c'));
        old.change('osd-dimensions', {'w': 5, 'h': 5});
        letGo();
        async.elapse(Duration.zero);
        expect(drawn(old), ['1 a 1280x720']);
        expect(drawn(), ['1 b 1280x720', '1 c 800x600']);
        expect(osd.size.value, const Size(800, 600));
      });
    });

    test('nothing mpv refuses reaches the app', () {
      run((async) {
        for (final name in ['osd-overlay', 'cursor-autohide', 'input-ime']) {
          mpv.errors[name] = MpvError.generic;
        }
        var ended = 0;
        for (final call in [
          osd.draw(1, 'a'),
          osd.setPointerAutoHide(null),
          osd.setTextInput(true),
        ]) {
          unawaited(call.then((_) => ended++));
        }
        async.elapse(Duration.zero);
        expect(ended, 3);
      });
    });

    test('an mpv that goes with a draw on its way is no failure', () {
      run((async) {
        mpv.hold('osd-overlay');
        var ended = 0;
        unawaited(osd.draw(1, 'a').then((_) => ended++));
        async.elapse(Duration.zero);
        mpv.emit(const MpvShutdown());
        async.elapse(Duration.zero);
        expect(ended, 1);

        unawaited(osd.draw(1, 'b').then((_) => ended++));
        osd.attach(mpv);
        unawaited(osd.draw(1, 'c').then((_) => ended++));
        async.elapse(Duration.zero);
        expect(ended, 3);
      });
    });

    test('after dispose nothing is told, and nothing fails', () {
      run((async) {
        var isOver = false;
        osd.input.listen(null, onDone: () => isOver = true);
        unawaited(osd.dispose());
        unawaited(osd.draw(1, 'a'));
        unawaited(osd.setPointerAutoHide(null));
        unawaited(osd.setTextInput(true));
        osd.letGo();
        resize(800, 600);
        async.elapse(Duration.zero);
        expect(isOver, isTrue);
        expect(drawn(), isEmpty);
        expect(mpv.sets, isEmpty);
      });
    });
  });
}
