import 'dart:async';
import 'dart:collection';

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/widgets.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'hit_test.dart';
import 'place.dart';
import 'renderer.dart';
import 'scene.dart';
import 'text_editing.dart';
import 'text_measurer.dart';

/// What the viewer did on an [OsdSurface].
@immutable
sealed class OsdEvent {
  const OsdEvent();
}

/// The window has another [size], or its screen another [scale]. Every scene
/// has to be built again.
final class OsdScreenChange extends OsdEvent {
  const OsdScreenChange(this.size, this.scale);

  final Size size;
  final double scale;
}

/// The pointer has come onto the part [id], also when a scene has moved the part
/// under a pointer that rests. Only an [OsdMove] right behind it means that the
/// viewer has moved: who gives a part the focus here takes it from a remote.
final class OsdEnter extends OsdEvent {
  const OsdEnter(this.id);

  final String id;
}

/// The pointer has left the part [id], or the part has gone.
final class OsdLeave extends OsdEvent {
  const OsdLeave(this.id);

  final String id;
}

/// Something the viewer does with the pointer.
sealed class OsdPointerEvent extends OsdEvent {
  const OsdPointerEvent(this.id, this.at, this.fraction);

  /// The part under the pointer or, once a button is down, the part it went
  /// down on. Null is the picture itself.
  final String? id;

  /// Where the pointer is.
  final Offset at;

  /// On a seek bar, the part of the film the pointer is at, from 0 to 1. What
  /// is beside the bar is at its end.
  final double? fraction;
}

final class OsdMove extends OsdPointerEvent {
  const OsdMove(super.id, super.at, super.fraction);
}

/// A step of the wheel, or of two fingers on a trackpad.
final class OsdWheel extends OsdPointerEvent {
  const OsdWheel(super.id, super.at, super.fraction, this.name);

  /// mpv's name of the step, such as `WHEEL_UP` or `Shift+WHEEL_LEFT`.
  final String name;
}

enum OsdButton {
  left('MBTN_LEFT'),
  middle('MBTN_MID'),
  right('MBTN_RIGHT'),
  back('MBTN_BACK'),
  forward('MBTN_FORWARD');

  const OsdButton(this.key);

  /// mpv's name of it.
  final String key;
}

/// Something the viewer does with a mouse button. A press ends in an
/// [OsdRelease] or an [OsdPressCancel], whatever happens in between.
sealed class OsdButtonEvent extends OsdPointerEvent {
  const OsdButtonEvent(super.id, super.at, super.fraction, this.button);

  final OsdButton button;
}

final class OsdPress extends OsdButtonEvent {
  const OsdPress(super.id, super.at, super.fraction, super.button);
}

/// The pointer has moved with the button down.
final class OsdDrag extends OsdButtonEvent {
  const OsdDrag(super.id, super.at, super.fraction, super.button);
}

final class OsdRelease extends OsdButtonEvent {
  const OsdRelease(super.id, super.at, super.fraction, super.button);
}

/// The press is over and nothing should come of it: its part has gone from the
/// scene, or its release got lost.
final class OsdPressCancel extends OsdButtonEvent {
  const OsdPressCancel(super.id, super.at, super.fraction, super.button);
}

/// The left button went up where it had gone down, on the same part, however
/// long that took. It follows the release. Behind a drag there is none.
final class OsdClick extends OsdPointerEvent {
  const OsdClick(super.id, super.at, super.fraction);
}

/// The left button went down a second time, soon after an [OsdClick] on the
/// same part. It follows the press, and no click follows it. So what somebody
/// may click again and again, such as a "+", acts on both.
///
/// When the first click has changed what is there, the second one is neither:
/// it was meant for what is gone.
final class OsdDoubleClick extends OsdPointerEvent {
  const OsdDoubleClick(super.id, super.at, super.fraction);
}

/// A key that no text field has taken.
final class OsdKeyEvent extends OsdEvent {
  const OsdKeyEvent(this.key);

  final OsdKey key;
}

/// The viewer has typed or moved the caret in the text field [id], with a press
/// also in one that isn't in use yet. A press where the caret is already tells
/// nothing here, so a field gets the focus by its [OsdPress].
///
/// The caller answers at once with a scene that has the field, with this [text]
/// and this [caret] or with what it makes of them. That goes for a letter it
/// refuses too: until then the field goes on from what was typed.
final class OsdTextChange extends OsdEvent {
  const OsdTextChange(this.id, this.text, this.caret);

  final String id;
  final String text;
  final int caret;
}

/// Enter in the text field [id].
final class OsdTextSubmit extends OsdEvent {
  const OsdTextSubmit(this.id, this.text);

  final String id;
  final String text;
}

/// Escape in the text field [id].
final class OsdTextCancel extends OsdEvent {
  const OsdTextCancel(this.id);

  final String id;
}

/// Draws scenes in an engine's window, one on each layer, and tells what the
/// viewer does with them.
///
/// It works in microtasks and with short timers, never by the app's frames,
/// which stand still while the app's window is hidden.
///
/// The topmost [OsdTextField] that has the focus and an id is in use, as long as
/// some of it shows and no modal scene lies over it. It takes what the viewer
/// types and pastes. Every other key goes to `onEvent`, and so does an arrow at
/// the end of the text, which can lead to what is beside the field.
class OsdSurface {
  /// Tells everything to [onEvent], which may call [show] and [dispose].
  OsdSurface(this._osd, this._measure, {required this._onEvent}) {
    _osd.size.addListener(_onScreen);
    _osd.scale.addListener(_onScreen);
    _input = _osd.input.listen(_onInput);
  }

  final EngineOsd _osd;
  final OsdTextMeasurer _measure;
  final void Function(OsdEvent event) _onEvent;
  late final StreamSubscription<OsdInput> _input;

  /// The highest first.
  final _layers = SplayTreeMap<int, _Layer>((a, b) => b.compareTo(a));

  /// How long a layer keeps still after a scene. 33 ms would let 31 draws into
  /// a second.
  static const _rest = Duration(milliseconds: 34);

  bool _isSettling = false;
  bool _isNewScreen = false;
  bool _isDisposed = false;

  /// Where the pointer was last seen. Null when nobody knows.
  Offset? _pointer;
  bool _hasLeft = false;

  /// The part the pointer is on, as far as it was told.
  String? _hovered;
  _Press? _press;

  /// The last click, as long as no press has followed it.
  _Click? _clicked;

  /// The last key that went down, when it went to a text field.
  String? _fieldKey;
  bool _isTyping = false;

  /// What the viewer made of a text field since a scene last showed it.
  ({String id, OsdTextEditing text})? _typed;

  /// Shows [scene] on [layer], over all layers with a lower number. Null clears
  /// the layer.
  ///
  /// A layer is drawn at most 30 times a second, and always ends with its
  /// newest scene.
  ///
  /// With a [barrier] the scene is modal: no layer below it gets the pointer or
  /// a key, and all that is beside its parts is a part with this id. So is a
  /// part of it without an id: a sheet's background needs one of its own, or a
  /// click between two rows counts as one beside the sheet.
  ///
  /// One that [isLeaving] is only drawn, while it fades or slides away: for the
  /// viewer it has gone already.
  void show(
    int layer,
    OsdScene? scene, {
    String? barrier,
    bool isLeaving = false,
  }) {
    final live = isLeaving ? null : scene;
    _layers.putIfAbsent(layer, _Layer.new)
      ..scene = scene
      ..live = live
      ..barrier = live == null ? null : barrier
      ..isNew = true;
    if (_typed case final typed? when live != null) {
      if (findPart(live, (part) => part.id == typed.id) != null) _typed = null;
    }
    _settleSoon();
  }

  /// Clears what it drew. Nothing is told or drawn any more.
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    unawaited(_input.cancel());
    _osd.size.removeListener(_onScreen);
    _osd.scale.removeListener(_onScreen);
    _layers.forEach((number, layer) {
      layer
        ..rest?.cancel()
        ..scene = null;
      unawaited(_draw(number, layer));
    });
    if (_isTyping) unawaited(_setTextInput(false));
  }

  void _onScreen() {
    _isNewScreen = true;
    // What is drawn was made for the old screen, so it isn't there yet for the
    // new one.
    for (final layer in _layers.values) {
      if (layer.drawn != '') layer.drawn = null;
    }
    _settleSoon();
  }

  /// So that what changes in one go is looked at once.
  void _settleSoon() {
    if (_isSettling) return;
    _isSettling = true;
    scheduleMicrotask(() {
      _isSettling = false;
      _settle();
    });
  }

  /// Draws the scenes whose time has come, and tells what the newest ones
  /// changed for the viewer.
  void _settle() {
    if (_isDisposed) return;
    var isAnyDue = false;
    _layers.forEach((number, layer) {
      if (!layer.isNew || layer.rest != null) return;
      isAnyDue = true;
      layer
        ..isNew = false
        ..rest = Timer(_rest, () {
          layer.rest = null;
          if (layer.isNew) _settle();
        });
      unawaited(_draw(number, layer));
    });

    final isTyping = _fieldInUse() != null;
    if (isTyping != _isTyping) {
      _isTyping = isTyping;
      unawaited(_setTextInput(isTyping));
    }

    final events = <OsdEvent>[];
    final press = _press;
    if (press != null && press.id != null && _find(press.id!) == null) {
      _press = null;
      events.add(_about(press, OsdPressCancel.new));
    }
    // No more often than scenes are drawn. A caller that moves a part away from
    // the pointer whenever it is entered would keep the app here for ever.
    if (isAnyDue) _hover(_hit(), events);
    if (_isNewScreen) {
      _isNewScreen = false;
      events.add(OsdScreenChange(_osd.size.value, _osd.scale.value));
    }
    _tell(events);
  }

  Future<void> _draw(int number, _Layer layer) async {
    try {
      final scene = layer.scene;
      final text = scene == null ? '' : renderScene(scene, _measure);
      if (text == layer.drawn) return;
      layer.drawn = text;
      await _osd.draw(number, text);
    } on Object catch (error, stack) {
      layer.drawn = null;
      _report(error, stack);
    }
  }

  Future<void> _setTextInput(bool active) async {
    try {
      await _osd.setTextInput(active);
    } on Object catch (error, stack) {
      _report(error, stack);
    }
  }

  void _tell(List<OsdEvent> events) {
    for (final event in events) {
      if (_isDisposed) return;
      _try(() => _onEvent(event));
    }
  }

  /// What [work] gives, or null when it throws.
  static T? _try<T>(T Function() work) {
    try {
      return work();
    } on Object catch (error, stack) {
      _report(error, stack);
      return null;
    }
  }

  /// A fault in a scene, in the player or in the engine. It goes to the app's
  /// error log, and the surface goes on.
  static void _report(Object error, StackTrace stack) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'sky_player_mpv',
        ),
      );

  void _onInput(OsdInput input) {
    switch (input) {
      case OsdPointerMove(:final x, :final y):
        _onMove(Offset(x, y));
      case OsdPointerLeave():
        _hasLeft = true;
        final events = <OsdEvent>[];
        _hover(null, events);
        _tell(events);
      case OsdPaste(:final text):
        if (_fieldInUse() case final field?) {
          _tell(_edit(field, (before) => before.insert(text)));
        }
      case OsdKey():
        _onKey(input);
    }
  }

  // The pointer.

  /// Where the pointer is, as far as anybody knows.
  Offset get _at => _pointer ?? Offset.zero;

  bool get _isInWindow {
    if (_hasLeft) return false;
    final at = _pointer;
    return at == null || (Offset.zero & _osd.size.value).contains(at);
  }

  /// What the pointer is on in the newest scenes.
  OsdHit? _hit() {
    final at = _pointer;
    if (at == null || !_isInWindow) return null;
    for (final _Layer(live: scene, :barrier) in _layers.values) {
      if (scene == null) continue;
      final hit = _try(() => hitTest(scene, at, _measure));
      if (hit != null) return hit;
      if (barrier != null) return _beside(barrier);
    }
    return null;
  }

  /// The topmost part with [id] in the newest scenes.
  OsdHit? _find(String id) {
    for (final _Layer(live: scene, :barrier) in _layers.values) {
      if (scene == null) continue;
      final found = findPart(scene, (part) => part.id == id);
      if (found != null) return found;
      if (barrier == id) return _beside(id);
    }
    return null;
  }

  /// All that is beside the parts of a modal scene.
  static OsdHit _beside(String barrier) =>
      OsdHit(OsdBox(Rect.largest, id: barrier), Offset.zero);

  /// Adds the leave and the enter for a pointer that is on [hit] now. While a
  /// button is down no part but the pressed one is entered.
  void _hover(OsdHit? hit, List<OsdEvent> events) {
    var id = hit?.part.id;
    if (_press case final press? when press.id != id) id = null;
    if (id == _hovered) return;
    if (_hovered case final left?) events.add(OsdLeave(left));
    if (id != null) events.add(OsdEnter(id));
    _hovered = id;
  }

  void _onMove(Offset at) {
    _pointer = at;
    _hasLeft = false;
    if (_press case final press?) {
      press.from ??= at;
      if (!_isNear(press.from, at)) press.isClick = false;
    }
    final hit = _hit();
    final events = <OsdEvent>[];
    _hover(hit, events);
    events.add(
      _press == null
          ? OsdMove(hit?.part.id, at, hit?.fractionAt(at.dx))
          : _about(_press!, OsdDrag.new),
    );
    _tell(events);
  }

  void _onWheel(String name) {
    final hit = _hit();
    _tell([OsdWheel(hit?.part.id, _at, hit?.fractionAt(_at.dx), name)]);
  }

  /// An event about [press]. It goes by the pressed part as it is now, which a
  /// new scene may have moved.
  T _about<T>(
    _Press press,
    T Function(String? id, Offset at, double? fraction, OsdButton button) event,
  ) {
    final part = press.id == null ? null : _find(press.id!);
    return event(press.id, _at, part?.fractionAt(_at.dx), press.button);
  }

  /// Whether the viewer means the same place with both. An unknown one can be
  /// any.
  bool _isNear(Offset? a, Offset? b) =>
      a == null ||
      b == null ||
      (a - b).distance <= kTouchSlop * _osd.scale.value;

  void _onPress(OsdButton button) {
    if (_hasLeft) {
      // It is back, or it couldn't press here. mpv can tell a press before the
      // move that led to it.
      _hasLeft = false;
      _pointer = null;
    }
    final events = <OsdEvent>[];
    if (_press case final lost?) events.add(_about(lost, OsdPressCancel.new));
    final hit = _hit();
    final id = hit?.part.id;
    final press = _Press(id, button, from: _pointer, before: _clicked);
    _press = press;
    _clicked = null;
    _hover(hit, events);
    if (hit?.part case final OsdTextField field when button == OsdButton.left) {
      // Before the press, so that every scene the press leads to has it.
      events.addAll(
        _edit(field, (text) => hit!.caretAt(_at.dx, _measure, text)!),
      );
    }
    events.add(_about(press, OsdPress.new));
    _tell(events);
  }

  /// It comes right behind the second press. mpv goes by the time alone, so the
  /// first click can have been elsewhere.
  void _onDoubleClick() {
    final press = _press;
    final first = press?.before;
    if (press == null || first == null) return;
    if (!press.isClick || !_isNear(first.at, press.from)) return;
    press.isClick = false;
    if (first.id == press.id) {
      _tell([_about(press, (id, at, part, _) => OsdDoubleClick(id, at, part))]);
    }
  }

  void _onRelease(OsdButton button) {
    final press = _press;
    if (press == null || press.button != button) return;
    _press = null;
    final hit = _hit();
    final events = <OsdEvent>[_about(press, OsdRelease.new)];
    if (press.isClick && _isInWindow && hit?.part.id == press.id) {
      _clicked = (id: press.id, at: _pointer);
      events.add(_about(press, (id, at, part, _) => OsdClick(id, at, part)));
    }
    _hover(hit, events);
    _tell(events);
  }

  // The keys.

  void _onKey(OsdKey key) {
    final isDown = key.phase == OsdKeyPhase.down;
    // Such as `Shift+Ctrl+LEFT`. The key itself can be a `+`.
    final split =
        key.name.substring(0, key.name.length - 1).lastIndexOf('+') + 1;
    final modifiers = key.name.substring(0, split);
    final name = key.name.substring(split);

    if (name.startsWith('WHEEL_')) {
      // mpv sends each step as a press.
      if (isDown) _onWheel(key.name);
      return;
    }
    for (final button in OsdButton.values) {
      if (name == '${button.key}_DBL') {
        if (isDown) _onDoubleClick();
        return;
      }
      if (name == button.key) {
        if (isDown) _onPress(button);
        if (key.phase == OsdKeyPhase.up) _onRelease(button);
        return;
      }
    }

    // A key goes where its down went: the Enter that submits a text presses
    // nothing behind it on its way up.
    if (isDown) _fieldKey = null;
    final isInField = _fieldKey == key.name;
    if (isDown || isInField && key.phase == OsdKeyPhase.repeat) {
      final field = _fieldInUse();
      final events = field == null ? null : _type(field, key, modifiers, name);
      if (events != null) {
        _fieldKey = key.name;
        _tell(events);
        return;
      }
    }
    if (!isInField) _tell([OsdKeyEvent(key)]);
  }

  OsdTextField? _fieldInUse() {
    final screen = Offset.zero & _osd.size.value;
    for (final _Layer(live: scene, :barrier) in _layers.values) {
      if (scene == null) continue;
      final field = fieldInUse(scene, screen);
      if (field != null || barrier != null) return field;
    }
    return null;
  }

  /// The text of [field], with what was typed since the newest scene.
  OsdTextEditing _textOf(OsdTextField field) => switch (_typed) {
    (:final id, :final text) when id == field.id => text,
    _ => OsdTextEditing.of(field),
  };

  /// What [key] does in [field]. Null when the field has no use for it.
  List<OsdEvent>? _type(
    OsdTextField field,
    OsdKey key,
    String modifiers,
    String name,
  ) {
    final isDown = key.phase == OsdKeyPhase.down;
    final typed = key.text ?? '';
    // Nothing can be selected, so Shift changes nothing.
    final modifier = modifiers.replaceFirst('Shift+', '');
    switch ((modifier, name.replaceFirst('KP_', ''))) {
      case ('' || 'Ctrl+', final arrow && ('LEFT' || 'RIGHT')):
        final moved = _edit(
          field,
          (text) => text.step(
            caretsIn(field, text, _measure),
            right: arrow == 'RIGHT',
            byWord: modifier.isNotEmpty,
          ),
        );
        // One that is held down until the end of the text stays in the field.
        return moved.isEmpty && isDown ? null : moved;
      case ('', 'BS'):
        return _edit(field, (text) => text.backspace());
      case ('', 'DEL'):
        return _edit(field, (text) => text.delete());
      case ('', 'HOME'):
        return _edit(field, (text) => text.moveTo(0));
      case ('', 'END'):
        return _edit(field, (text) => text.moveTo(text.text.length));
      case ('', 'ENTER'):
        return [if (isDown) OsdTextSubmit(field.id!, _textOf(field).text)];
      case ('', 'ESC'):
        return [if (isDown) OsdTextCancel(field.id!)];
      case ('', _) when typed.isNotEmpty:
        return _edit(field, (text) => text.insert(typed));
      default:
        return null;
    }
  }

  /// Changes the text of [field], and tells it when that made a difference.
  List<OsdEvent> _edit(
    OsdTextField field,
    OsdTextEditing Function(OsdTextEditing text) change,
  ) {
    final before = _textOf(field);
    final after = _try(() => change(before)) ?? before;
    if (identical(after, before)) return const [];
    _typed = (id: field.id!, text: after);
    return [OsdTextChange(field.id!, after.text, after.caret)];
  }
}

class _Layer {
  /// What is drawn, and what of it the viewer can still use.
  OsdScene? scene;
  OsdScene? live;

  /// Makes [live] modal.
  String? barrier;

  /// Whether [scene] is still to be drawn.
  bool isNew = false;

  /// Runs for a while after a scene, and keeps the next one back.
  Timer? rest;

  /// What it shows. Null when nothing is known to fit the screen: a draw has
  /// failed, or the screen has changed.
  String? drawn = '';
}

class _Press {
  _Press(this.id, this.button, {required this.from, required this.before})
    : isClick = button == OsdButton.left;

  final String? id;
  final OsdButton button;

  /// Where it went down, as soon as anybody knows.
  Offset? from;

  /// The click before it, if nothing came in between.
  final _Click? before;

  /// Whether a click can still come of it.
  bool isClick;
}

/// A click on the part [id], [at] a place that may be unknown.
typedef _Click = ({String? id, Offset? at});
