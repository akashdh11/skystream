import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';

const _white = Color(0xFFFFFFFF);

OsdBox _box(String? id, double left, double top, double width, double height) =>
    OsdBox(Rect.fromLTWH(left, top, width, height), id: id, fill: _white);

/// A button at the top left, from 0 to 50 both ways.
final _play = _box('play', 0, 0, 50, 50);

/// The button to the right of [_play].
final _next = _box('next', 50, 0, 50, 50);

/// From 100 to 300, 24 high with its middle at 212.
OsdSeekBar _seek({double left = 100, double width = 200}) => OsdSeekBar(
  Rect.fromLTWH(left, 200, width, 24),
  id: 'seek',
  height: 4,
  color: _white,
  bufferedColor: _white,
  trackColor: _white,
);

/// A field whose text starts at 100, ten pixels a character.
OsdTextField _field(
  String text,
  int caret, {
  String? id = 'search',
  bool focused = true,
  bool showsCaret = true,
  TextDirection? direction,
}) => OsdTextField(
  const Rect.fromLTWH(100, 300, 200, 40),
  id: id,
  text: text,
  caret: caret,
  focused: focused,
  showsCaret: showsCaret,
  size: 20,
  color: _white,
  direction: direction,
);

String _rendered(List<OsdPart> parts) =>
    renderScene(OsdScene(parts), const FakeOsdTextMeasurer());

/// An event in a few words, so that a test can list a whole sequence. The left
/// button isn't named.
String _words(OsdEvent event) {
  String text(String text, int caret) => text.replaceRange(caret, caret, '|');
  String about(OsdPointerEvent event) {
    final part = event.id ?? 'the picture';
    final fraction = event.fraction;
    return fraction == null ? part : '$part at $fraction';
  }

  String press(String what, OsdButtonEvent event) {
    final button = event.button;
    final by = button == OsdButton.left ? '' : ' with ${button.name}';
    return '$what ${about(event)}$by';
  }

  return switch (event) {
    OsdScreenChange(:final size, :final scale) =>
      'screen ${size.width.round()}x${size.height.round()}, scale $scale',
    OsdEnter(:final id) => 'enter $id',
    OsdLeave(:final id) => 'leave $id',
    OsdMove() => 'move on ${about(event)}',
    OsdWheel(:final name) => '$name on ${about(event)}',
    OsdPress() => press('press', event),
    OsdDrag() => press('drag', event),
    OsdRelease() => press('release', event),
    OsdPressCancel() => press('cancel', event),
    OsdClick() => 'click ${about(event)}',
    OsdDoubleClick() => 'double click ${about(event)}',
    OsdKeyEvent(:final key) => 'key ${key.name} ${key.phase.name}',
    OsdTextChange(:final id, text: final typed, :final caret) =>
      '$id: ${text(typed, caret)}',
    OsdTextSubmit(:final id, text: final typed) => '$id: Enter on $typed',
    OsdTextCancel(:final id) => '$id: Escape',
  };
}

/// Says whether anybody listens.
class _Value<T> extends ValueNotifier<T> {
  _Value(super._value);

  bool get isHeard => hasListeners;
}

/// The port's fake, which can't hold a button down and forgets what a layer
/// showed before.
class _Osd implements EngineOsd {
  _Osd(this._async);

  final FakeAsync _async;
  final fake = FakeEngineOsd();
  final _input = StreamController<OsdInput>.broadcast();

  /// Every draw, with its time in milliseconds.
  final draws = <({int ms, int layer, String text})>[];

  /// What the next draw does instead of drawing.
  Future<void> Function()? fault;

  void send(OsdInput input) => _input.add(input);

  @override
  Stream<OsdInput> get input => _input.stream;

  @override
  Future<void> draw(int layer, String assEvents) {
    if (fault case final instead?) {
      fault = null;
      return instead();
    }
    draws.add((
      ms: _async.elapsed.inMilliseconds,
      layer: layer,
      text: assEvents,
    ));
    return fake.draw(layer, assEvents);
  }

  @override
  final _Value<Size> size = _Value(const Size(1920, 1080));

  @override
  final _Value<double> scale = _Value(1);

  bool get isHeard => size.isHeard || scale.isHeard || _input.hasListener;

  @override
  Future<void> setTextInput(bool active) => fake.setTextInput(active);

  @override
  Future<void> setPointerAutoHide(Duration? after) =>
      fake.setPointerAutoHide(after);

  @override
  Future<void> setPictureInsets({
    double leftFraction = 0,
    double rightFraction = 0,
  }) => fake.setPictureInsets(
    leftFraction: leftFraction,
    rightFraction: rightFraction,
  );
}

/// Fails while it [isBroken].
class _Measurer extends FakeOsdTextMeasurer {
  _Measurer({super.rightToLeft});

  bool isBroken = false;

  @override
  double width(
    String text,
    double size,
    FontWeight weight, {
    TextDirection? direction,
    String? family,
  }) =>
      isBroken ? throw StateError('no fonts') : super.width(text, size, weight);
}

/// A surface in a window of 1920 by 1080, and a viewer in front of it.
class _Screen {
  _Screen(this.async, {bool rightToLeft = false})
    : osd = _Osd(async),
      measurer = _Measurer(rightToLeft: rightToLeft) {
    surface = OsdSurface(
      osd,
      measurer,
      onEvent: (event) {
        events.add(event);
        onEvent?.call(event);
      },
    );
  }

  final FakeAsync async;
  final _Osd osd;
  final _Measurer measurer;
  late final OsdSurface surface;

  /// What the player does about an event.
  void Function(OsdEvent event)? onEvent;

  final events = <OsdEvent>[];
  final errors = <Object>[];

  /// What was told since the last look, in words.
  List<String> get news {
    async.flushMicrotasks();
    final news = [for (final event in events) _words(event)];
    events.clear();
    return news;
  }

  /// The texts the draws brought to [layer], in order.
  List<String> drawn([int layer = 0]) => [
    for (final draw in osd.draws)
      if (draw.layer == layer) draw.text,
  ];

  /// Shows [parts] and gives them the time to arrive.
  void show(List<OsdPart>? parts, {int layer = 0, String? barrier}) {
    final scene = parts == null ? null : OsdScene(parts);
    surface.show(layer, scene, barrier: barrier);
    wait(100);
  }

  void wait(int ms) => async.elapse(Duration(milliseconds: ms));

  void _send(OsdInput input) {
    osd.send(input);
    async.flushMicrotasks();
  }

  void move(double x, double y) => _send(OsdPointerMove(x, y));
  void leave() => _send(const OsdPointerLeave());
  void paste(String text) => _send(OsdPaste(text));

  void down([String name = 'MBTN_LEFT', String? text]) =>
      _send(OsdKey(name, OsdKeyPhase.down, text: text));
  void repeat(String name, [String? text]) =>
      _send(OsdKey(name, OsdKeyPhase.repeat, text: text));
  void up([String name = 'MBTN_LEFT']) => _send(OsdKey(name, OsdKeyPhase.up));

  void press([String name = 'MBTN_LEFT']) {
    down(name);
    up(name);
  }

  /// Types [text], a key for each character.
  void type(String text) {
    for (final character in text.characters) {
      down(character, character);
      up(character);
    }
  }
}

/// What a player's controls do, in words.
class _Player {
  final did = <String>[];

  void playOrPause() => did.add('play or pause');
  void next() => did.add('next');
  void scrubTo(double fraction) => did.add('scrub to $fraction');
  void changeVolume(int step) => did.add('volume $step');
  void search(String text, int caret) => did.add('search $text');
  void onKey(OsdKey key) => did.add('key ${key.name} ${key.phase.name}');
}

/// Runs [body] in fake time. When it is done, the surface leaves nothing
/// running, listens to nothing and has reported no error the test didn't take.
void _test(
  String name,
  void Function(_Screen screen) body, {
  bool rightToLeft = false,
}) => test(
  name,
  () => fakeAsync((async) {
    final screen = _Screen(async, rightToLeft: rightToLeft);
    final onError = FlutterError.onError;
    FlutterError.onError = (details) => screen.errors.add(details.exception);
    addTearDown(() => FlutterError.onError = onError);
    body(screen);
    screen.surface.dispose();
    async.flushMicrotasks();
    expect(async.pendingTimers, isEmpty);
    expect(screen.osd.isHeard, isFalse);
    expect(screen.errors, isEmpty);
  }),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('drawing', () {
    _test('a scene is drawn on its layer, and null clears the layer', (screen) {
      screen.show([_play], layer: 2);
      expect(screen.osd.fake.layers, {
        2: _rendered([_play]),
      });
      screen.show(null, layer: 2);
      expect(screen.osd.fake.layers, isEmpty);
    });

    _test('one that is leaving is drawn, and is gone for the viewer', (screen) {
      final half = [
        OsdGroup([_play], opacity: 0.5),
      ];
      screen
        ..show([_play], barrier: 'beside')
        ..move(25, 25)
        ..down();
      expect(screen.news.last, 'press play');
      screen.surface.show(
        0,
        OsdScene(half),
        barrier: 'beside',
        isLeaving: true,
      );
      screen.wait(100);
      expect(screen.osd.fake.layers, {0: _rendered(half)});
      expect(screen.news, ['cancel play', 'leave play']);
      screen
        ..up()
        ..press();
      expect(screen.news.join(), isNot(matches('play|beside')));
      // And it can come back.
      screen.show([_play]);
      expect(screen.news, ['enter play']);
    });

    _test('nobody types into a line of one that is leaving', (screen) {
      final field = _field('name', 4);
      screen.show([field]);
      expect(screen.osd.fake.calls.last, 'text-input:true');
      screen.surface.show(0, OsdScene([field]), isLeaving: true);
      screen.wait(100);
      expect(screen.osd.fake.calls.last, 'text-input:false');
      expect(screen.news, isEmpty);
      screen
        ..type('a')
        ..paste('b');
      expect(screen.news, ['key a down', 'key a up']);
    });

    _test('the same scene is not drawn twice', (screen) {
      screen
        ..show([_box('play', 0, 0, 50, 50)])
        ..show([_box('play', 0, 0, 50, 50)])
        ..show([_box('another id', 0, 0, 50, 50)]);
      expect(screen.drawn(), hasLength(1));
      screen
        ..show([])
        ..show(null)
        ..show(null, layer: 1);
      expect(screen.drawn(), hasLength(2));
      expect(screen.drawn(1), isEmpty);
    });

    _test('thirty draws a second at most, and the newest one last', (screen) {
      OsdScene at(int ms) => OsdScene([_box(null, ms.toDouble(), 0, 9, 9)]);
      for (var ms = 0; ms < 3000; ms += 5) {
        screen.surface
          ..show(0, at(ms))
          ..show(1, at(-ms));
        screen.wait(5);
      }
      screen.wait(100);
      for (final layer in [0, 1]) {
        final times = [
          for (final draw in screen.osd.draws)
            if (draw.layer == layer) draw.ms,
        ];
        for (final from in times) {
          final second = times.where((ms) => ms >= from && ms < from + 1000);
          expect(second.length, lessThanOrEqualTo(30));
        }
        expect(times.length, greaterThan(80), reason: 'it still moves');
      }
      expect(screen.drawn().last, _rendered([_box(null, 2995, 0, 9, 9)]));
      expect(screen.drawn(1).last, _rendered([_box(null, -2995, 0, 9, 9)]));
    });

    _test('a scene comes at once when none came just before', (screen) {
      screen.surface.show(0, OsdScene([_play]));
      screen.async.flushMicrotasks();
      expect(screen.osd.draws.last.ms, 0);
      screen.wait(500);
      screen.surface.show(0, OsdScene([_next]));
      screen.async.flushMicrotasks();
      expect(screen.osd.draws.last.ms, 500);
    });

    _test('of scenes shown in one go only the last is drawn', (screen) {
      screen.surface
        ..show(0, OsdScene([_play]))
        ..show(0, OsdScene([_next]));
      screen.wait(100);
      expect(screen.drawn(), [
        _rendered([_next]),
      ]);
      screen.surface.show(0, OsdScene([_play]));
      screen.async.flushMicrotasks();
      screen.surface.show(0, OsdScene([_next]));
      screen.async.flushMicrotasks();
      screen.surface.show(0, OsdScene([_play]));
      screen.wait(100);
      expect(screen.drawn(), hasLength(2), reason: 'it is back where it was');
    });

    _test('nothing runs while nothing changes', (screen) {
      screen.show([_play, _seek()]);
      expect(screen.async.pendingTimers, isEmpty);
      for (var x = 0.0; x < 400; x++) {
        screen.move(x, x / 2);
      }
      expect(screen.async.pendingTimers, isEmpty);
      expect(screen.drawn(), hasLength(1), reason: 'a pointer draws nothing');
    });

    _test('a new size and a new scale are told once', (screen) {
      screen.osd
        ..size.value = const Size(1280, 720)
        ..scale.value = 1.5;
      expect(screen.news, ['screen 1280x720, scale 1.5']);
      screen.show([_play]);
      expect(screen.news, isEmpty);
    });

    _test('at a new size the same scene is drawn again', (screen) {
      // mpv stretches the old one until then, and would do so for good.
      screen
        ..show([_play])
        ..show([_next], layer: 1)
        ..show(null, layer: 1);
      screen.osd.size.value = const Size(1280, 720);
      screen.wait(100);
      expect(screen.drawn(), hasLength(1), reason: 'the player shows it anew');
      screen
        ..show([_play])
        ..show([_play])
        ..show(null, layer: 1);
      expect(screen.drawn(), hasLength(2));
      expect(screen.drawn(1), hasLength(2), reason: 'it was clear already');
    });
  });

  group('the pointer', () {
    _test('moving over a row and off it reports enter and leave', (screen) {
      screen
        ..show([_play, _next])
        ..move(200, 200)
        ..move(10, 10)
        ..move(20, 10)
        ..move(60, 10)
        ..move(60, 60);
      expect(screen.news, [
        'move on the picture',
        'enter play',
        'move on play',
        'move on play',
        'leave play',
        'enter next',
        'move on next',
        'leave next',
        'move on the picture',
      ]);
    });

    _test('leaving the window leaves the part', (screen) {
      screen
        ..show([_play])
        ..move(10, 10)
        ..leave();
      expect(screen.news, ['enter play', 'move on play', 'leave play']);
      screen.move(10, 10);
      expect(screen.news, ['enter play', 'move on play']);
    });

    _test('on a seek bar a move says where in the film it is', (screen) {
      screen
        ..show([_seek()])
        ..move(150, 212);
      expect(screen.news, ['enter seek', 'move on seek at 0.25']);
    });

    _test('a pointer that rests is told what moves under it', (screen) {
      List<OsdPart> list(double scrolled) => [
        OsdGroup(
          [for (var i = 0; i < 9; i++) _box('row $i', 0, i * 40, 100, 40)],
          clip: const Rect.fromLTWH(0, 0, 100, 120),
          offset: Offset(0, -scrolled),
        ),
      ];
      screen
        ..show(list(0))
        ..move(10, 100);
      expect(screen.news, ['enter row 2', 'move on row 2']);
      screen.show(list(10));
      expect(screen.news, isEmpty);
      screen.show(list(80));
      expect(screen.news, ['leave row 2', 'enter row 4']);
      screen.show(null);
      expect(screen.news, ['leave row 4']);
      screen
        ..leave()
        ..show(list(0));
      expect(screen.news, isEmpty);
    });

    _test('a part that flees from the pointer does not hang the app', (screen) {
      final there = OsdScene([_play]);
      const away = OsdScene([]);
      var told = 0;
      screen.onEvent = (event) {
        if (++told > 500) return;
        if (event is OsdEnter) screen.surface.show(0, away);
        if (event is OsdLeave) screen.surface.show(0, there);
      };
      screen
        ..show([_play])
        ..move(10, 10)
        ..wait(1000);
      expect(told, inInclusiveRange(10, 32));
    });

    _test('the highest layer is hit first', (screen) {
      screen
        ..show([_box('high', 0, 0, 50, 50)], layer: 5)
        ..show([_box('low', 0, 0, 100, 50)], layer: 1)
        ..move(10, 10)
        ..move(60, 10);
      expect(screen.news, [
        'enter high',
        'move on high',
        'leave high',
        'enter low',
        'move on low',
      ]);
    });

    _test('beside a modal scene the pointer is on its barrier', (screen) {
      final panel = [_box('panel', 50, 0, 50, 50)];
      screen
        ..show([_box('low', 0, 0, 100, 50)])
        ..show(panel, layer: 1, barrier: 'beside')
        ..move(60, 10)
        ..move(10, 10)
        ..press()
        ..press('WHEEL_UP');
      expect(screen.news, [
        'enter panel',
        'move on panel',
        'leave panel',
        'enter beside',
        'move on beside',
        'press beside',
        'release beside',
        'click beside',
        'WHEEL_UP on beside',
      ]);
      screen.show(panel, layer: 1);
      expect(screen.news, ['leave beside', 'enter low']);
      screen
        ..show(null, layer: 1, barrier: 'beside')
        ..move(60, 10);
      expect(screen.news, ['move on low']);
    });

    _test('the wheel is told once a step, with what is under it', (screen) {
      screen
        ..show([_play, _seek()])
        ..press('WHEEL_UP')
        ..move(150, 212);
      expect(screen.news, [
        'WHEEL_UP on the picture',
        'enter seek',
        'move on seek at 0.25',
      ]);
      screen
        ..press('WHEEL_DOWN')
        ..press('Shift+WHEEL_UP')
        ..press('Ctrl+WHEEL_LEFT');
      expect(screen.news, [
        'WHEEL_DOWN on seek at 0.25',
        'Shift+WHEEL_UP on seek at 0.25',
        'Ctrl+WHEEL_LEFT on seek at 0.25',
      ]);
    });

    _test('every event of the pointer says where it is', (screen) {
      screen
        ..show([_play])
        ..move(10, 11)
        ..press('WHEEL_UP')
        ..down()
        ..move(12, 13)
        ..up();
      final places = [
        for (final event in screen.events.whereType<OsdPointerEvent>())
          event.at,
      ];
      expect(places, const [
        Offset(10, 11),
        Offset(10, 11),
        Offset(10, 11),
        Offset(12, 13),
        Offset(12, 13),
        Offset(12, 13),
      ]);
    });
  });

  group('a mouse button', () {
    _test('a click reports the id it went down and up on', (screen) {
      screen
        ..show([_play, _next])
        ..move(10, 10);
      expect(screen.news, ['enter play', 'move on play']);
      screen.press();
      expect(screen.news, ['press play', 'release play', 'click play']);
    });

    _test('goes down on a part only after the pointer came onto it', (screen) {
      screen
        ..show([_play])
        ..move(60, 10);
      screen.news;
      // The second scene has to wait for its turn, and the press is faster.
      screen.surface.show(0, OsdScene([_play]));
      screen.async.flushMicrotasks();
      screen.surface.show(0, OsdScene([_play, _next]));
      screen.press();
      expect(screen.news, [
        'enter next',
        'press next',
        'release next',
        'click next',
      ]);
    });

    _test('let go on another part is no click', (screen) {
      screen
        ..show([_play, _next])
        ..move(10, 10);
      screen.news;
      screen
        ..down()
        ..move(60, 10)
        ..up();
      expect(screen.news, [
        'press play',
        'leave play',
        'drag play',
        'release play',
        'enter next',
      ]);
      screen
        ..down()
        ..move(60, 60)
        ..up();
      expect(screen.news, [
        'press next',
        'leave next',
        'drag next',
        'release next',
      ]);
      screen
        ..down()
        ..move(60, 10)
        ..up();
      expect(screen.news, [
        'press the picture',
        'drag the picture',
        'release the picture',
        'enter next',
      ]);
    });

    _test('is told on the picture too', (screen) {
      screen
        ..show([_play])
        ..move(500, 500)
        ..press();
      expect(screen.news, [
        'move on the picture',
        'press the picture',
        'release the picture',
        'click the picture',
      ]);
    });

    _test('is on the picture before the pointer was ever seen', (screen) {
      screen
        ..show([_play])
        ..press();
      expect(screen.news, [
        'press the picture',
        'release the picture',
        'click the picture',
      ]);
    });

    _test('says which one it is', (screen) {
      screen
        ..show([_play])
        ..move(10, 10);
      screen.news;
      for (final (name, button) in [
        ('MBTN_LEFT', ''),
        ('MBTN_MID', ' with middle'),
        ('MBTN_RIGHT', ' with right'),
        ('MBTN_BACK', ' with back'),
        ('MBTN_FORWARD', ' with forward'),
        ('Ctrl+MBTN_LEFT', ''),
      ]) {
        screen.press(name);
        expect(screen.news, [
          'press play$button',
          'release play$button',
          // The others are for shortcuts: a right click is no choice.
          if (button.isEmpty) 'click play',
        ], reason: name);
      }
      screen.press('MBTN9');
      expect(screen.news, ['key MBTN9 down', 'key MBTN9 up']);
    });

    /// The second click of a double one, as mpv sends it.
    void secondClick(_Screen screen, [String button = 'MBTN_LEFT']) => screen
      ..down(button)
      ..press('${button}_DBL')
      ..up(button);

    _test('a second press is a double click and no further click', (screen) {
      screen
        ..show([_play])
        ..press();
      expect(screen.news, [
        'press the picture',
        'release the picture',
        'click the picture',
      ]);
      secondClick(screen);
      expect(screen.news, [
        'press the picture',
        'double click the picture',
        'release the picture',
      ]);
      // mpv counts from one again.
      screen.press();
      expect(screen.news, [
        'press the picture',
        'release the picture',
        'click the picture',
      ]);
      screen.move(10, 10);
      screen.news;
      screen.press('MBTN_RIGHT');
      secondClick(screen, 'MBTN_RIGHT');
      expect(screen.news, [
        'press play with right',
        'release play with right',
        'press play with right',
        'release play with right',
      ]);
    });

    _test('two quick clicks on two parts are two clicks', (screen) {
      screen
        ..show([_play, _next])
        ..move(10, 10)
        ..press()
        ..move(60, 10);
      screen.news;
      secondClick(screen);
      expect(screen.news, ['press next', 'release next', 'click next']);
      // Also when both are on the picture.
      screen
        ..move(500, 500)
        ..press()
        ..move(700, 500);
      screen.news;
      secondClick(screen);
      expect(screen.news, [
        'press the picture',
        'release the picture',
        'click the picture',
      ]);
    });

    _test('a double click counts once when its first half changes the scene', (
      screen,
    ) {
      // "Skip intro" goes, and the second half falls on the picture. The hand
      // is never quite still.
      screen
        ..show([_play])
        ..move(10, 10)
        ..press()
        ..show(null)
        ..move(13, 10);
      screen.news;
      secondClick(screen);
      expect(screen.news, ['press the picture', 'release the picture']);
      screen.press();
      expect(screen.news, [
        'press the picture',
        'release the picture',
        'click the picture',
      ]);
      // A button opens a panel, and the second half falls on one of its rows.
      screen
        ..show([_play])
        ..press()
        ..show([_box('row', 0, 0, 50, 50)], layer: 1, barrier: 'beside');
      screen.news;
      secondClick(screen);
      expect(screen.news, ['press row', 'release row']);
    });

    _test('a press that was no click starts no double click', (screen) {
      screen
        ..show([_play])
        ..move(10, 10)
        ..press()
        ..down()
        ..move(60, 60)
        ..up()
        ..move(10, 10);
      screen.news;
      secondClick(screen);
      expect(screen.news, ['press play', 'release play', 'click play']);
    });

    _test('a drag is no click, wherever it ends', (screen) {
      List<OsdPart> list(double top) => [
        OsdGroup([_box('row', 0, 0, 500, 50)], offset: Offset(0, top)),
      ];
      // The list goes along with the pointer, and so does the row under it.
      screen
        ..show(list(0))
        ..move(10, 10);
      screen.news;
      screen
        ..down()
        ..move(10, 210)
        ..show(list(200))
        ..up();
      expect(screen.news.last, 'release row');
      // There and back again.
      screen
        ..down()
        ..move(100, 210)
        ..move(10, 210)
        ..up();
      expect(screen.news.last, 'release row');
      // A hand that isn't quite still. On this screen 18 are 36.
      screen
        ..osd.scale.value = 2
        ..down()
        ..move(46, 210)
        ..up();
      expect(screen.news.last, 'click row');
      screen
        ..down()
        ..move(83, 210)
        ..up();
      expect(screen.news.last, 'release row');
    });

    _test('dragging the bar reports fractions, also outside it', (screen) {
      screen
        ..show([_seek(), _play])
        ..move(150, 212);
      screen.news;
      screen
        ..down()
        ..move(200, 212)
        ..move(250, 900)
        ..move(10, 10)
        ..move(2500, -40)
        ..leave()
        ..move(-7, 212)
        ..move(175, 212)
        ..up();
      expect(screen.news, [
        'press seek at 0.25',
        'drag seek at 0.5',
        'leave seek',
        'drag seek at 0.75',
        'drag seek at 0.0',
        'drag seek at 1.0',
        'drag seek at 0.0',
        'enter seek',
        'drag seek at 0.375',
        'release seek at 0.375',
      ], reason: 'a drag is no click');
    });

    _test('a drag goes by the bar as it is now', (screen) {
      screen
        ..show([_seek()])
        ..move(200, 212)
        ..down();
      screen.news;
      screen
        ..show([
          OsdGroup([_seek(width: 100)], offset: const Offset(50, 0)),
        ])
        ..move(175, 212);
      expect(screen.news, ['drag seek at 0.25']);
    });

    _test('a drag goes on while its part is out of view', (screen) {
      List<OsdPart> list(double scrolled) => [
        OsdGroup(
          [_play],
          clip: const Rect.fromLTWH(0, 0, 100, 100),
          offset: Offset(0, -scrolled),
        ),
      ];
      screen
        ..show(list(0))
        ..move(10, 10)
        ..down();
      screen.news;
      screen
        ..show(list(500))
        ..move(20, 20)
        ..up();
      expect(screen.news, ['leave play', 'drag play', 'release play']);
    });

    _test('a press ends without a click when its part goes', (screen) {
      for (final without in [
        <OsdPart>[_next],
        null,
      ]) {
        screen
          ..show([_play, _seek()])
          ..move(150, 212)
          ..down();
        screen.news;
        screen.show(without);
        expect(screen.news, ['cancel seek', 'leave seek']);
        screen
          ..move(160, 212)
          ..up()
          ..move(500, 500);
        expect(screen.news, ['move on the picture', 'move on the picture']);
      }
    });

    _test('a press on the picture outlives every scene', (screen) {
      screen
        ..show([_play])
        ..move(500, 500)
        ..down()
        ..show(null)
        ..up();
      expect(screen.news, [
        'move on the picture',
        'press the picture',
        'release the picture',
        'click the picture',
      ]);
    });

    _test('a press whose release got lost ends with the next one', (screen) {
      screen
        ..show([_play])
        ..move(10, 10)
        ..down()
        ..move(500, 500);
      screen.news;
      screen
        ..down('MBTN_RIGHT')
        ..up();
      expect(screen.news, ['cancel play', 'press the picture with right']);
      screen
        ..up('MBTN_RIGHT')
        ..up('MBTN_RIGHT');
      expect(screen.news, ['release the picture with right']);
    });

    _test('let go outside the window is no click', (screen) {
      screen
        ..show([_play])
        ..move(500, 500);
      screen.news;
      // A press that mpv calls off comes like this too, from its own place.
      screen
        ..down()
        ..leave()
        ..up();
      expect(screen.news, ['press the picture', 'release the picture']);
      screen.move(500, 500);
      screen.news;
      screen
        ..down()
        ..move(500, 1081)
        ..up();
      expect(screen.news, [
        'press the picture',
        'drag the picture',
        'release the picture',
      ]);
    });

    _test('a tap whose place comes late clicks no wrong part', (screen) {
      // A finger moves the pointer and presses at once, and mpv may tell the
      // press first.
      screen
        ..show([_play])
        ..move(500, 500)
        ..leave();
      screen.news;
      screen
        ..down()
        ..move(10, 10)
        ..up();
      expect(screen.news, [
        'press the picture',
        'drag the picture',
        'release the picture',
        'enter play',
      ]);
      // Not even the one it tapped before.
      screen.leave();
      screen.news;
      screen.press();
      expect(screen.news, [
        'press the picture',
        'release the picture',
        'click the picture',
      ]);
      // The way to its place is no drag.
      screen.leave();
      screen.news;
      screen
        ..down()
        ..move(500, 500)
        ..up();
      expect(screen.news, [
        'press the picture',
        'drag the picture',
        'release the picture',
        'click the picture',
      ]);
    });

    _test('no click comes of it when a modal scene comes or goes', (screen) {
      final panel = [_box('panel', 50, 0, 50, 50)];
      screen.move(500, 500);
      screen.news;
      screen
        ..down()
        ..show(panel, layer: 1, barrier: 'beside')
        ..up();
      expect(screen.news, [
        'press the picture',
        'release the picture',
        'enter beside',
      ]);
      screen
        ..down()
        ..show(null, layer: 1)
        ..up();
      expect(screen.news, ['press beside', 'cancel beside', 'leave beside']);
    });
  });

  group('a key', () {
    _test('is passed on in all its phases', (screen) {
      screen
        ..show([_play, _field('ab', 1, focused: false)])
        ..down('RIGHT')
        ..repeat('RIGHT')
        ..up('RIGHT')
        ..type('a');
      expect(screen.news, [
        'key RIGHT down',
        'key RIGHT repeat',
        'key RIGHT up',
        'key a down',
        'key a up',
      ]);
    });

    _test('is passed on with its text', (screen) {
      screen.down('SPACE', ' ');
      final event = screen.events.single as OsdKeyEvent;
      expect(event.key, const OsdKey('SPACE', OsdKeyPhase.down, text: ' '));
    });
  });

  group('a text field in use', () {
    /// Shows a field that takes every change, as a player's search does.
    void search(_Screen screen, String text, int caret) {
      screen
        ..onEvent = (event) {
          if (event case OsdTextChange(:final text, :final caret)) {
            screen.surface.show(0, OsdScene([_field(text, caret)]));
          }
        }
        ..show([_field(text, caret)]);
      screen.news;
    }

    _test('typing edits the focused field', (screen) {
      search(screen, 'Holow', 3);
      screen.type('l');
      expect(screen.news, ['search: Holl|ow']);
      screen
        ..type('नि')
        ..type('👍');
      expect(screen.news.last, 'search: Hollनि👍|ow');
      screen.wait(100);
      expect(screen.drawn().last, _rendered([_field('Hollनि👍ow', 8)]));
      search(screen, '', 0);
      for (final (name, text) in [
        ('SHARP', '#'),
        ('SPACE', ' '),
        ('KP5', '5'),
        ('KP_DEC', '.'),
      ]) {
        screen
          ..down(name, text)
          ..up(name);
      }
      expect(screen.news.last, 'search: # 5.|');
    });

    _test('paste inserts the text', (screen) {
      search(screen, 'a b', 2);
      screen.paste('Hollow\r\nPeak\n');
      expect(screen.news, ['search: a Hollow Peak|b']);
    });

    _test('takes the keys that move and erase', (screen) {
      for (final (name, result) in [
        ('BS', 'one tw|three'),
        ('DEL', 'one two|hree'),
        ('LEFT', 'one tw|othree'),
        ('RIGHT', 'one twot|hree'),
        ('HOME', '|one twothree'),
        ('END', 'one twothree|'),
        ('Ctrl+LEFT', 'one |twothree'),
        ('Ctrl+RIGHT', 'one twothree|'),
        ('Shift+LEFT', 'one tw|othree'),
        ('Shift+Ctrl+LEFT', 'one |twothree'),
        ('Shift+BS', 'one tw|three'),
        ('KP_DEL', 'one two|hree'),
        ('KP_HOME', '|one twothree'),
      ]) {
        search(screen, 'one twothree', 7);
        screen.press(name);
        expect(screen.news, ['search: $result'], reason: name);
      }
    });

    _test('takes a held key as often as it repeats', (screen) {
      search(screen, 'abcd', 4);
      screen
        ..down('BS')
        ..repeat('BS')
        ..repeat('BS')
        ..up('BS');
      expect(screen.news, ['search: abc|', 'search: ab|', 'search: a|']);
    });

    _test('tells nothing when a key changes nothing', (screen) {
      search(screen, 'ab', 0);
      screen
        ..press('BS')
        ..press('HOME')
        ..paste('\n');
      expect(screen.news, isEmpty);
    });

    _test('an arrow with nowhere to go in it goes to the player', (screen) {
      for (final (text, caret, name) in [
        ('ab', 2, 'RIGHT'),
        ('ab', 0, 'LEFT'),
        ('ab', 0, 'Ctrl+LEFT'),
        ('', 0, 'LEFT'),
        ('', 0, 'RIGHT'),
      ]) {
        search(screen, text, caret);
        screen
          ..down(name)
          ..repeat(name)
          ..up(name);
        expect(screen.news, [
          'key $name down',
          'key $name repeat',
          'key $name up',
        ], reason: '$name in "$text"');
      }
    });

    _test('a held arrow stops at the end of the text', (screen) {
      search(screen, 'ab', 0);
      screen.down('RIGHT');
      for (var i = 0; i < 5; i++) {
        screen.repeat('RIGHT');
      }
      screen.up('RIGHT');
      expect(screen.news, ['search: a|b', 'search: ab|']);
    });

    _test('in Arabic its arrows go the way they point', rightToLeft: true, (
      screen,
    ) {
      search(screen, 'سلام', 1);
      screen.press('LEFT');
      expect(screen.news, ['search: سل|ام']);
      screen.press('RIGHT');
      expect(screen.news, ['search: س|لام']);
    });

    _test('Enter submits and Escape cancels, once a press', (screen) {
      search(screen, 'Peak', 2);
      for (final enter in ['ENTER', 'KP_ENTER']) {
        screen
          ..down(enter, '')
          ..repeat(enter, '')
          ..up(enter);
        expect(screen.news, ['search: Enter on Peak'], reason: enter);
      }
      screen
        ..down('ESC')
        ..repeat('ESC')
        ..up('ESC');
      expect(screen.news, ['search: Escape']);
    });

    _test('leaves shortcuts and other keys to the player', (screen) {
      search(screen, 'ab', 1);
      for (final (name, text) in [
        ('Ctrl+f', null),
        ('Ctrl+f', 'f'),
        ('Alt+x', 'x'),
        ('Shift+Meta+x', 'x'),
        ('Ctrl++', '+'),
        ('Ctrl+HOME', null),
        ('Alt+LEFT', null),
        ('TAB', null),
        ('UP', null),
        ('F11', ''),
        ('PLAYPAUSE', null),
      ]) {
        screen
          ..down(name, text)
          ..up(name);
        expect(screen.news, [
          'key $name down',
          'key $name up',
        ], reason: '$name $text');
      }
      screen.type('+');
      expect(screen.news, ['search: a+|b']);
    });

    _test('a key belongs to who got it first', (screen) {
      // The shortcut that opens the search doesn't type into it.
      screen
        ..show([_play])
        ..down('s', 's')
        ..show([_field('', 0)])
        ..repeat('s', 's')
        ..up('s');
      expect(screen.news, ['key s down', 'key s repeat', 'key s up']);
      // The Enter that closes it presses nothing behind it.
      screen
        ..down('ENTER')
        ..show([_play])
        ..repeat('ENTER')
        ..up('ENTER');
      expect(screen.news, ['search: Enter on ']);
      screen.press('ENTER');
      expect(screen.news, ['key ENTER down', 'key ENTER up']);
    });

    _test('no letter gets lost while the next scene takes its time', (screen) {
      screen
        ..show([_field('', 0)])
        ..type('ab')
        ..show([_play], layer: 1)
        ..type('c')
        ..press('LEFT')
        ..type('d')
        ..press('ENTER');
      expect(screen.news, [
        'search: a|',
        'search: ab|',
        'search: abc|',
        'search: ab|c',
        'search: abd|c',
        'search: Enter on abdc',
      ]);
    });

    _test('the player has the last word on the text', (screen) {
      screen
        ..onEvent = (event) {
          if (event is OsdTextChange) {
            final digits = event.text.replaceAll(RegExp(r'\D'), '');
            screen.surface.show(0, OsdScene([_field(digits, digits.length)]));
          }
        }
        ..show([_field('', 0)])
        ..type('1x2');
      expect(screen.news, ['search: 1|', 'search: 1x|', 'search: 12|']);
    });

    _test('is the topmost one', (screen) {
      screen
        ..show([_field('low', 0, id: 'low')])
        ..show([
          _field('a', 0, id: 'a'),
          _field('b', 0, id: 'b'),
          _field('c', 0, id: 'c', focused: false),
          _field('d', 0, id: null),
        ], layer: 1)
        ..type('x');
      expect(screen.news, ['b: x|b']);
    });

    _test('takes nothing while nobody can see it', (screen) {
      final field = _field('ab', 1);
      for (final (why, group) in [
        ('faded out', OsdGroup([field], opacity: 0)),
        (
          'scrolled out of its frame',
          OsdGroup([field], clip: const Rect.fromLTWH(0, 0, 300, 300)),
        ),
        ('off the screen', OsdGroup([field], offset: const Offset(0, 780))),
      ]) {
        screen
          ..show([group])
          ..press('ENTER')
          ..paste('x');
        expect(screen.news, ['key ENTER down', 'key ENTER up'], reason: why);
      }
      expect(screen.osd.fake.calls, isEmpty);
      // A part of it is enough.
      screen
        ..show([
          OsdGroup([field], offset: const Offset(0, 779)),
        ])
        ..press('BS');
      expect(screen.news, ['search: |b']);
    });

    _test('takes nothing under a modal scene', (screen) {
      screen
        ..show([_field('ab', 1)])
        ..show([_play], layer: 1, barrier: 'beside');
      for (final name in ['ENTER', 'ESC', 'LEFT']) {
        screen.press(name);
        expect(screen.news, ['key $name down', 'key $name up']);
      }
      screen.paste('x');
      expect(screen.news, isEmpty);
      expect(screen.osd.fake.calls, ['text-input:true', 'text-input:false']);
      // The one in the modal scene itself does.
      screen
        ..show([_field('', 0, id: 'own')], layer: 1, barrier: 'beside')
        ..type('x');
      expect(screen.news, ['own: x|']);
    });

    _test('without one a paste goes nowhere', (screen) {
      screen
        ..show([_field('a', 0, focused: false)])
        ..paste('b');
      expect(screen.news, isEmpty);
    });

    _test('input methods work as long as one is there', (screen) {
      final calls = screen.osd.fake.calls;
      screen.show([_field('', 0, focused: false)]);
      expect(calls, isEmpty);
      screen
        ..show([_field('', 0)])
        ..show([_field('a', 1)])
        // Its caret blinks.
        ..show([_field('a', 1, showsCaret: false)])
        ..show([_field('a', 1)])
        ..show([_field('', 0, id: 'other')]);
      expect(calls, ['text-input:true']);
      screen.show([_field('', 0, focused: false)]);
      expect(calls, ['text-input:true', 'text-input:false']);
      calls.clear();
      screen
        ..show([_field('', 0)])
        ..show(null);
      expect(calls, ['text-input:true', 'text-input:false']);
    });
  });

  group('a click into a text field', () {
    _test('puts the caret there', (screen) {
      screen
        ..show([
          OsdGroup([_field('abcd', 0)], offset: const Offset(40, 0)),
        ])
        ..move(171, 320);
      screen.news;
      screen.press();
      expect(screen.news, [
        'search: abc|d',
        'press search',
        'release search',
        'click search',
      ]);
      // It is there now, whether a scene has shown it yet or not.
      screen.press();
      expect(screen.news, ['press search', 'release search', 'click search']);
      screen.type('x');
      expect(screen.news, ['search: abcx|d']);
    });

    _test('puts it into one that is not in use yet', (screen) {
      screen
        ..show([_field('abcd', 0, focused: false)])
        ..move(121, 320);
      screen.news;
      screen.down();
      expect(screen.news, ['search: ab|cd', 'press search']);
    });

    _test('leaves what was just typed into another one there', (screen) {
      screen
        ..show([
          _field('ab', 2),
          OsdGroup([
            _field('cd', 0, id: 'other', focused: false),
          ], offset: const Offset(0, 100)),
        ])
        ..move(111, 420);
      screen.news;
      screen
        ..type('x')
        ..down();
      expect(screen.news, ['search: abx|', 'other: c|d', 'press other']);
    });

    _test('leaves it with any other button', (screen) {
      screen
        ..show([_field('abcd', 0)])
        ..move(121, 320);
      screen.news;
      screen.down('MBTN_RIGHT');
      expect(screen.news, ['press search with right']);
    });
  });

  group('what fails', () {
    const text = OsdText(
      'Hollow Peak',
      id: 'title',
      at: Offset(0, 0),
      size: 20,
      width: 200,
      color: _white,
    );

    _test('a scene that cannot be drawn is followed by the next', (screen) {
      screen
        ..show([_play])
        ..measurer.isBroken = true
        ..show([_play, text]);
      expect(screen.errors, [isA<StateError>()]);
      screen.errors.clear();
      screen
        ..measurer.isBroken = false
        ..show([_play, text]);
      expect(screen.drawn(), [
        _rendered([_play]),
        _rendered([_play, text]),
      ]);
    });

    _test('a text that cannot be measured is not hit', (screen) {
      screen
        ..show([text, _seek()])
        ..measurer.isBroken = true
        ..move(10, 10);
      expect(screen.news, ['move on the picture']);
      expect(screen.errors, [isA<StateError>()]);
      screen
        ..move(150, 212)
        ..down()
        ..move(10, 10);
      expect(screen.news, [
        'enter seek',
        'move on seek at 0.25',
        'press seek at 0.25',
        'leave seek',
        'drag seek at 0.0',
      ]);
      screen.errors.clear();
    });

    _test('a letter that cannot be measured is typed all the same', (screen) {
      screen
        ..show([_field('ab', 1)])
        ..measurer.isBroken = true
        ..press('LEFT');
      // It doesn't move the caret, so it goes on: nobody is shut in here.
      expect(screen.news, ['key LEFT down', 'key LEFT up']);
      expect(screen.errors, [isA<StateError>()]);
      screen.errors.clear();
      screen.type('x');
      expect(screen.news, ['search: ax|b']);
    });

    _test('a draw that fails is made up for by the next scene', (screen) {
      for (final fault in [
        () => throw StateError('mpv is gone'),
        () => Future<void>.error(StateError('mpv is gone')),
      ]) {
        screen
          ..show(null)
          ..osd.draws.clear()
          ..osd.fault = fault
          ..show([_play]);
        expect(screen.drawn(), isEmpty);
        expect(screen.errors, [isA<StateError>()]);
        screen.errors.clear();
        screen.show([_play]);
        expect(screen.drawn(), [
          _rendered([_play]),
        ]);
      }
    });

    _test('a player that throws hears the next event', (screen) {
      screen
        ..onEvent = ((event) => throw StateError('no such button'))
        ..show([_play])
        ..move(10, 10)
        ..press();
      expect(screen.news, [
        'enter play',
        'move on play',
        'press play',
        'release play',
        'click play',
      ]);
      expect(screen.errors, hasLength(5));
      screen.errors.clear();
      screen.show([_next]);
      expect(screen.news, ['leave play']);
      expect(screen.drawn().last, _rendered([_next]));
      screen.errors.clear();
    });
  });

  test('an arrow goes by the direction a field is given', () async {
    // Shown as the Hebrew word, a space, and "abc" at the right end.
    final osd = FakeEngineOsd();
    final events = <OsdEvent>[];
    final surface = OsdSurface(
      osd,
      await OsdTextMeasurer.load(),
      onEvent: events.add,
    )..show(0, OsdScene([_field('abc אבג', 0, direction: TextDirection.rtl)]));
    osd.press('LEFT');
    await pumpEventQueue();
    surface.dispose();
    expect(events.map(_words), contains('search: abc |אבג'));
  });

  test('a player needs little more than a scene and a switch', () async {
    final osd = FakeEngineOsd();
    final player = _Player();
    final surface = OsdSurface(
      osd,
      const FakeOsdTextMeasurer(),
      onEvent: (event) => switch (event) {
        OsdClick(id: null) => player.playOrPause(),
        OsdClick(id: 'next') => player.next(),
        OsdPress(id: 'seek', :final fraction?) ||
        OsdDrag(id: 'seek', :final fraction?) => player.scrubTo(fraction),
        OsdWheel(id: null, name: 'WHEEL_UP') => player.changeVolume(1),
        OsdTextChange(:final text, :final caret) => player.search(text, caret),
        OsdKeyEvent(:final key) => player.onKey(key),
        _ => null,
      },
    )..show(0, OsdScene([_next, _seek(), _field('', 0)]));

    osd
      ..press('MBTN_LEFT')
      ..move(60, 10)
      ..press('MBTN_LEFT')
      ..move(150, 212)
      ..press('MBTN_LEFT')
      ..move(500, 500)
      ..press('WHEEL_UP')
      ..press('h', text: 'h')
      ..press('F11');
    await pumpEventQueue();
    surface.dispose();
    expect(player.did, [
      'play or pause',
      'next',
      'scrub to 0.25',
      'volume 1',
      'search h',
      'key F11 down',
      'key F11 up',
    ]);
    expect(osd.layers, isEmpty);
  });

  group('dispose', () {
    _test('clears what was drawn and ends the typing', (screen) {
      screen
        ..show([_play])
        ..show([_field('', 0)], layer: 3)
        ..show([_next], layer: 4)
        ..show(null, layer: 4);
      screen.osd.draws.clear();
      screen.surface.dispose();
      expect([
        for (final draw in screen.osd.draws) (draw.layer, draw.text),
      ], unorderedEquals([(0, ''), (3, '')]));
      screen.surface.dispose();
      expect(screen.osd.draws, hasLength(2));
      expect(screen.osd.fake.calls, ['text-input:true', 'text-input:false']);
    });

    _test('is the end of everything', (screen) {
      screen
        ..show([_play])
        ..move(10, 10)
        ..down();
      screen.surface.show(0, OsdScene([_next]));
      screen.async.flushMicrotasks();
      screen.surface
        ..show(0, OsdScene([_seek()]))
        ..dispose();
      screen.news;
      final draws = screen.osd.draws.length;
      screen.surface
        ..show(0, OsdScene([_play]))
        ..show(1, OsdScene([_play]));
      screen
        ..move(20, 10)
        ..up()
        ..press('a')
        ..osd.size.value = const Size(10, 10)
        ..osd.scale.value = 2
        ..wait(1000);
      expect(screen.news, isEmpty);
      expect(screen.osd.draws, hasLength(draws));
    });

    _test('in the middle of an event is the end too', (screen) {
      screen
        ..show([_play])
        ..move(10, 10)
        ..onEvent = (event) {
          if (event is OsdRelease) screen.surface.dispose();
        };
      screen.news;
      screen.press();
      expect(screen.news, ['press play', 'release play']);
      expect(screen.osd.fake.layers, isEmpty);
    });
  });
}
