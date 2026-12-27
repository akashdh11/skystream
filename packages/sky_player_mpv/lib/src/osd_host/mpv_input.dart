import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_client.dart';
import '../client/mpv_error.dart';
import '../client/mpv_event.dart';
import 'accent_joiner.dart';
import 'viewer_keyboard.dart';

/// Keys, clicks, pointer moves, typing and pasting in mpv's window.
///
/// It lives as long as the engine. mpv can be lost and started again under it,
/// so it is given each one with [attach], and remembers in between what it was
/// told. Nothing here ever fails.
final class MpvInput {
  MpvInput(this._keyboard);

  static const _section = 'sky_input';

  /// What the bound keys call themselves in mpv's messages.
  static const _key = 'sky-key';
  static const _close = 'sky-close';
  static const _leave = 'sky-leave';

  final ViewerKeyboard _keyboard;
  late final _accents = AccentJoiner(_keyboard);
  final _inputMethods = MpvValue<bool>(
    (mpv, active) => mpv.setProperty('input-ime', active),
  );

  final _input = StreamController<OsdInput>.broadcast();
  final _closeRequests = StreamController<void>.broadcast();
  late final _pointer = _Pointer(_input.add);

  MpvClient? _mpv;
  StreamSubscription<MpvEvent>? _events;

  /// What is down, by mpv's name for it and as it went out. Whatever mpv says
  /// of any other key, it neither repeats nor goes up.
  final _down = <String, OsdKey>{};

  /// The character of the key that mpv called off last, until it tells of the
  /// next one.
  String? _calledOff;

  /// What mpv told while the clipboard was read.
  final _behindPaste = Queue<void Function()>();
  bool _isPasting = false;

  /// What the viewer does in the window.
  Stream<OsdInput> get input => _input.stream;

  /// The viewer wants the window closed. mpv leaves it open.
  Stream<void> get closeRequests => _closeRequests.stream;

  /// Takes the place of the mpv before.
  void attach(MpvClient mpv) {
    detach();
    _mpv = mpv;
    _events = mpv.events.listen(_onEvent, onDone: detach);
    if (!mpv.isAlive) return;
    mpv.observeProperty('mouse-pos');
    _inputMethods.attach(mpv);
    unawaited(_takeKeys(mpv));
  }

  /// Lets go of the mpv there is, and of what is down. What waited for that mpv
  /// ends, and what it still tells doesn't count.
  void detach() {
    _mpv = null;
    unawaited(_events?.cancel());
    _events = null;
    _calledOff = null;
    _behindPaste.clear();
    _isPasting = false;
    _accents.drop();
    _inputMethods.detach();
    _pointer.reset();
    _letUp();
  }

  /// Ends what is down without a click: the pointer leaves before a button goes
  /// up. When mpv lets go of it later, that is nothing new.
  void letGo() {
    if (_down.isNotEmpty) _pointer.leaveDuring(_letUp);
  }

  /// Input methods work only while the viewer types, or they would swallow the
  /// shortcuts. So do accents.
  Future<void> setTextInput(bool active) {
    _accents.isTyping = active;
    return _inputMethods.set(active);
  }

  /// Ends both streams. No mpv may be attached after it.
  Future<void> dispose() async {
    detach();
    unawaited(_input.close());
    unawaited(_closeRequests.close());
  }

  Future<void> _takeKeys(MpvClient mpv) async {
    await answerOf(
      mpv.command([
        'define-section',
        _section,
        _bindings(mpv.clientName),
        'force',
      ]),
    );
    if (mpv != _mpv) return;
    await answerOf(
      mpv.command([
        'enable-section',
        _section,
        'allow-hide-cursor+allow-vo-dragging',
      ]),
    );
  }

  /// Every key comes here, and mpv does nothing by itself. Keys without a
  /// character, mouse buttons among them, bring the pointer's place along: mpv
  /// tells of a click before it tells of the move that led to it.
  static String _bindings(String client) =>
      '''
ANY_UNICODE nonscalable script-binding $client/$_key
UNMAPPED nonscalable script-binding $client/$_key \${=mouse-pos}
CLOSE_WIN script-binding $client/$_close
MOUSE_MOVE ignore
MOUSE_ENTER ignore
MOUSE_LEAVE script-binding $client/$_leave
''';

  void _onEvent(MpvEvent event) {
    switch (event) {
      case MpvPropertyChange(name: 'mouse-pos', :final value):
        _inTurn(() => _pointer.update(value));
      case MpvClientMessage(
        args: [
          'key-binding',
          final binding,
          final state,
          final name,
          final text,
          _,
          final place,
          ...,
        ],
      ):
        switch (binding) {
          case _key:
            _inTurn(() => _onKey(state, name, text, place));
          case _close when state.startsWith('p') || state.startsWith('d'):
            _closeRequests.add(null);
          case _leave:
            _inTurn(_pointer.leave);
        }
      default:
    }
  }

  /// Does [work] now, or behind the paste that is under way: an Enter must not
  /// overtake the text it submits.
  void _inTurn(void Function() work) =>
      _isPasting ? _behindPaste.add(work) : work();

  /// [state] begins with a letter for the phase: `d` for down, `r` for a
  /// repeat, `u` for up, and `p` when mpv hears of a key only once. An `m`
  /// follows for a mouse button, and a `c` when mpv calls it off because
  /// another one goes down.
  void _onKey(String state, String name, String text, String place) {
    final modifiers = _modifiers.stringMatch(name)!;
    final typed = name.substring(modifiers.length);

    // On Wayland a key that is still down goes down again when a modifier joins
    // it: c and a quick Shift are `c`, then `C`. Nobody typed that one.
    final isStillDown = state[0] == 'd' && typed.toLowerCase() == _calledOff;
    _calledOff = state[2] == 'c' && typed.length == 1
        ? typed.toLowerCase()
        : null;
    if (isStillDown) return;

    if (state[1] == 'm') return _onButton(state, name, place);
    if (state[0] == 'd' || state[0] == 'p') {
      _onKeyDown(name, modifiers, typed, text);
    }
    if (state[0] == 'r') _repeat(name);
    if (state[0] == 'u' || state[0] == 'p') _goUp(name);
  }

  void _onKeyDown(String name, String modifiers, String typed, String text) {
    // A letter of another script has the name of its key on a US keyboard, so
    // that shortcuts keep their places. The text is what it types.
    final whole = _keyboard.wholeText(typed);
    final letter = whole ?? typed;
    final usKey = _otherScript.hasMatch(letter)
        ? _keyboard.usKeyOf(letter)
        : null;
    final key = OsdKey(
      '$modifiers${usKey ?? letter}',
      OsdKeyPhase.down,
      text: text.isEmpty ? _keypad[name] : whole ?? text,
    );
    // With Caps Lock it is `Ctrl+V`.
    if (key.name == 'Shift+INS' || key.name.toLowerCase() == 'ctrl+v') {
      _accents.flush().forEach(_input.add);
      unawaited(_paste(_mpv!));
      return;
    }
    final out = _accents.add(key);
    out.forEach(_input.add);
    if (out.isNotEmpty) _down[name] = out.last;
  }

  void _onButton(String state, String name, String place) {
    final at = place.startsWith('{') ? jsonDecode(place) : null;
    if (state[0] == 'u') {
      _pointer.update(at, now: true);
    } else {
      _pointer.press(name, at);
      _input.add(_down[name] = OsdKey(name, OsdKeyPhase.down));
    }
    if (state[0] == 'd') return;
    if (state[2] == 'c') return letGo();
    _goUp(name);
    _pointer.release(name);
  }

  void _repeat(String name) {
    if (_down[name] case OsdKey(:final name, :final text)) {
      _input.add(OsdKey(name, OsdKeyPhase.repeat, text: text));
    }
  }

  void _goUp(String name) {
    if (_down.remove(name) case OsdKey(:final name)) {
      _input.add(OsdKey(name, OsdKeyPhase.up));
    }
  }

  void _letUp() => _down.keys.toList().forEach(_goUp);

  /// Reads the clipboard, then goes on with what came meanwhile.
  Future<void> _paste(MpvClient mpv) async {
    _isPasting = true;
    // mpv looks at the clipboard only when it is asked to. The other program
    // has 200 ms to hand its text over. On Wayland mpv also gives up when the
    // text is the same as the last time, so what it has counts in any case.
    await answerOf(mpv.command(['update-clipboard', 'text', 200]));
    final text = await answerOf(mpv.getProperty('clipboard/text'));
    if (mpv != _mpv) return;
    _isPasting = false;
    if (text is String && text.isNotEmpty) _input.add(OsdPaste(text));
    while (_behindPaste.isNotEmpty && !_isPasting) {
      _behindPaste.removeFirst()();
    }
  }
}

final _modifiers = RegExp(r'^(\w+\+)*');

/// A letter or a sign that isn't Latin. Latin letters are shortcuts by what
/// they are, wherever they stand.
final _otherScript = RegExp(
  r'^(?!\p{Script=Latin})[\p{L}\p{M}]',
  unicode: true,
);

/// What the keys of the keypad type: mpv tells only their names.
const _keypad = {
  'KP0': '0',
  'KP1': '1',
  'KP2': '2',
  'KP3': '3',
  'KP4': '4',
  'KP5': '5',
  'KP6': '6',
  'KP7': '7',
  'KP8': '8',
  'KP9': '9',
  'KP_DEC': '.',
  'KP_ADD': '+',
  'KP_SUBTRACT': '-',
  'KP_MULTIPLY': '*',
  'KP_DIVIDE': '/',
};

/// Tells where the pointer is, at most sixty times a second, but at once when a
/// button goes down or up.
final class _Pointer {
  _Pointer(this._tell);

  static const _pause = Duration(microseconds: 16667);

  final void Function(OsdInput input) _tell;

  /// The place told last. Null while the pointer is outside.
  OsdPointerMove? _told;

  /// The place that waits for the end of the pause.
  OsdPointerMove? _next;
  Timer? _timer;

  bool _hovers = false;

  /// The buttons that are down.
  final _buttons = <String>{};

  /// Takes what mpv's `mouse-pos` says. While a button is down the pointer
  /// counts outside the window too, and so does a finger, which never hovers.
  void update(Object? value, {bool now = false}) {
    if (value case {
      'x': final num x,
      'y': final num y,
      'hover': final bool hovers,
    }) {
      _hovers = hovers;
      if (hovers || _buttons.isNotEmpty) {
        _move(OsdPointerMove(x.toDouble(), y.toDouble()), now: now);
      } else {
        _leave();
      }
    }
  }

  void leave() {
    if (_buttons.isEmpty) _leave();
  }

  /// [button] is about to go down at [place], a value of `mouse-pos`.
  void press(String button, Object? place) {
    _buttons.add(button);
    update(place, now: true);
  }

  /// [button] has gone up.
  void release(String button) {
    _buttons.remove(button);
    if (_buttons.isEmpty && !_hovers) _leave();
  }

  /// To whoever listens the pointer is gone while [work] is done. Then it comes
  /// back, if it hovers.
  void leaveDuring(void Function() work) {
    final place = _next ?? _told;
    reset();
    work();
    if (_hovers && place != null) _move(place);
  }

  void reset() {
    _buttons.clear();
    _leave();
    _timer?.cancel();
    _timer = null;
  }

  void _move(OsdPointerMove place, {bool now = false}) {
    if (_timer != null && !now) {
      _next = place;
      return;
    }
    _next = null;
    if (place == _told) return;
    _told = place;
    _tell(place);
    _timer?.cancel();
    _timer = Timer(_pause, () {
      _timer = null;
      if (_next case final next?) _move(next);
    });
  }

  void _leave() {
    _next = null;
    if (_told == null) return;
    _told = null;
    _tell(const OsdPointerLeave());
  }
}

/// A value mpv is to have: the last one given here. Every new mpv gets it too.
///
/// One request is on its way at a time, since mpv may carry out two in either
/// order. Of the values that come meanwhile only the last goes next, so they
/// can't pile up.
final class MpvValue<T extends Object> {
  MpvValue(this._request);

  /// Asks mpv to take a value.
  final Future<Object?> Function(MpvClient mpv, T value) _request;

  MpvClient? _mpv;
  T? _wanted;

  /// What the mpv there is was asked to take, whether it did or not.
  T? _asked;

  /// The request on its way.
  Completer<void>? _busy;

  /// Its future ends when mpv has [value] or a newer one, or refuses it.
  /// Without an mpv it ends at once.
  Future<void> set(T value) {
    _wanted = value;
    return _bring();
  }

  void attach(MpvClient mpv) {
    detach();
    _mpv = mpv;
    unawaited(_bring());
  }

  /// Ends every future of [set].
  void detach() {
    _mpv = null;
    _asked = null;
    _busy?.complete();
    _busy = null;
  }

  Future<void> _bring() async {
    final mpv = _mpv;
    // The first one to wake up takes the newest value along for all the others.
    while (mpv == _mpv && _busy != null && _wanted != _asked) {
      await _busy!.future;
    }
    if (mpv == null || mpv != _mpv) return;
    if (_wanted != _asked) {
      _asked = _wanted;
      final busy = _busy = Completer();
      unawaited(
        answerOf(_request(mpv, _wanted as T)).whenComplete(() {
          if (busy != _busy) return;
          _busy = null;
          busy.complete();
        }),
      );
    }
    await _busy?.future;
  }
}

/// What mpv answers to [request]. Null where it refuses, or has gone.
Future<Object?> answerOf(Future<Object?> request) async {
  try {
    return await request;
  } on MpvException {
    return null;
  } on StateError {
    return null;
  }
}
