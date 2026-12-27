import 'dart:async';
import 'dart:math';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_client.dart';
import '../client/mpv_event.dart';
import 'mpv_input.dart';
import 'viewer_keyboard.dart';

/// Draws the app's controls in mpv's window, and tells what the viewer does
/// there.
///
/// It lives as long as the engine. mpv can be lost and started again under it,
/// so it is given each one with [attach], and brings it all that the one before
/// had. Nothing here ever fails, and without an mpv every call is kept for the
/// next.
final class MpvOsd implements EngineOsd {
  /// [keyboard] is the viewer's, see [MpvInput]. [placePicture] leaves parts of
  /// the window's width free of the picture, whichever mpv there is.
  MpvOsd(ViewerKeyboard keyboard, {required this._placePicture})
    : _input = MpvInput(keyboard);

  final PlacePicture _placePicture;
  final MpvInput _input;
  final _size = ValueNotifier(Size.zero);
  final _scale = ValueNotifier<double>(1);
  final _pointerHiding = MpvValue<Object>(
    (mpv, after) => mpv.setProperty('cursor-autohide', after),
  );

  /// What each layer shows.
  final _pictures = <int, _Picture>{};

  /// The layers the mpv there is was given.
  final _layers = <int, MpvValue<_Picture>>{};

  MpvClient? _mpv;
  StreamSubscription<MpvEvent>? _events;

  @override
  ValueListenable<Size> get size => _size;

  @override
  ValueListenable<double> get scale => _scale;

  @override
  Stream<OsdInput> get input => _input.input;

  /// The viewer wants the window closed. mpv leaves it open.
  Stream<void> get closeRequests => _input.closeRequests;

  /// Takes the place of the mpv before.
  void attach(MpvClient mpv) {
    detach();
    _mpv = mpv;
    _events = mpv.events.listen(_onEvent, onDone: detach);
    if (!mpv.isAlive) return;
    mpv
      ..observeProperty('osd-dimensions')
      ..observeProperty('display-hidpi-scale');
    _pointerHiding.attach(mpv);
    _pictures.keys.forEach(_show);
    _input.attach(mpv);
  }

  /// Lets go of the mpv there is, and of the keys and buttons that are down.
  /// What waited for that mpv ends, and what it still tells doesn't count.
  void detach() {
    _mpv = null;
    unawaited(_events?.cancel());
    _events = null;
    for (final layer in _layers.values) {
      layer.detach();
    }
    _layers.clear();
    _pointerHiding.detach();
    _input.detach();
  }

  /// Ends what is down without a click: the pointer leaves before a button goes
  /// up. For when the system takes the pointer over, to drag the window.
  void letGo() => _input.letGo();

  /// mpv fits the picture to the window, so at a new size the old one stands
  /// where it belongs until a new one is drawn.
  @override
  Future<void> draw(int layer, String assEvents) async {
    if (assEvents.isEmpty) {
      _pictures.remove(layer);
      await _layers[layer]?.set(('', _size.value));
    } else {
      _pictures[layer] = (assEvents, _size.value);
      await _show(layer);
    }
  }

  @override
  Future<void> setTextInput(bool active) => _input.setTextInput(active);

  @override
  Future<void> setPointerAutoHide(Duration? after) =>
      _pointerHiding.set(switch (after) {
        null => 'no',
        <= Duration.zero => 'always',
        // mpv takes half a minute at most.
        _ => min(after.inMilliseconds, 30000),
      });

  @override
  Future<void> setPictureInsets({
    double leftFraction = 0,
    double rightFraction = 0,
  }) => _placePicture(left: leftFraction, right: rightFraction);

  /// Lets go of mpv and ends both streams. No mpv may be attached after it.
  Future<void> dispose() async {
    detach();
    await _input.dispose();
  }

  void _onEvent(MpvEvent event) {
    switch (event) {
      // Without a window both sides are 0, and the scale is null. mpv keeps
      // what it was given to draw until the window is back.
      case MpvPropertyChange(
            name: 'osd-dimensions',
            value: {'w': final num width, 'h': final num height},
          )
          when width > 0 && height > 0:
        _size.value = Size(width.toDouble(), height.toDouble());
        // What was drawn before there was any size.
        for (final MapEntry(key: layer, value: (text, size))
            in _pictures.entries.toList()) {
          if (size.isEmpty) unawaited(draw(layer, text));
        }
      case MpvPropertyChange(
        name: 'display-hidpi-scale',
        value: final num scale,
      ):
        _scale.value = scale.toDouble();
      default:
    }
  }

  /// Brings [layer] to mpv, unless it waits for the first size.
  Future<void> _show(int layer) async {
    final mpv = _mpv;
    final picture = _pictures[layer]!;
    if (mpv == null || picture.$2.isEmpty) return;
    final shown = _layers.putIfAbsent(layer, () {
      return MpvValue((mpv, picture) => _draw(mpv, layer, picture))
        ..attach(mpv);
    });
    await shown.set(picture);
  }

  /// A layer without a text is hidden. The format `none` would end it, and with
  /// it the renderer mpv has made for it: the next picture would wait for its
  /// fonts to be found again, up to 5 ms on a fast computer. Empty and not
  /// hidden, it counts as changed for every picture of the film, and mpv then
  /// sends the other layers to the graphics card anew each time.
  static Future<Object?> _draw(MpvClient mpv, int layer, _Picture picture) {
    final (text, size) = picture;
    return mpv.commandNamed('osd-overlay', {
      'id': layer,
      'format': 'ass-events',
      'data': text,
      'res_x': size.width.toInt(),
      'res_y': size.height.toInt(),
      // The higher one draws on top. mpv takes 32 bits.
      'z': layer.clamp(-0x80000000, 0x7FFFFFFF),
      'hidden': text.isEmpty,
    });
  }
}

/// Leaves parts of the window's width free of the picture.
typedef PlacePicture = Future<void> Function({
  required double left,
  required double right,
});

/// ASS event text, and the size of the window it was made for.
typedef _Picture = (String, Size);
