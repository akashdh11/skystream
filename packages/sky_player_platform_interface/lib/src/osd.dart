import 'dart:ui' show Size;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:meta/meta.dart';

import 'value_type.dart';

/// The drawing and input channel of an engine that draws its own controls.
/// The desktop engine implements it with mpv's on-screen display.
abstract interface class EngineOsd {
  /// The drawing area in pixels. It changes with the window, and is zero until
  /// that has first come up.
  ValueListenable<Size> get size;

  /// How many of those pixels make one logical pixel on the window's screen.
  ValueListenable<double> get scale;

  /// Replaces what [layer] shows with [assEvents], which is ASS event text.
  /// An empty string clears the layer. Higher layers draw on top.
  Future<void> draw(int layer, String assEvents);

  /// Keys, clicks, pointer moves and pasted text in the engine's window.
  Stream<OsdInput> get input;

  /// Tells the window whether the viewer is typing into a text field. Input
  /// methods work only while they are, so they never swallow a shortcut.
  Future<void> setTextInput(bool active);

  /// Hides the pointer once it has rested for [after]. Null keeps it visible,
  /// and [Duration.zero] keeps it hidden.
  Future<void> setPointerAutoHide(Duration? after);

  /// Leaves parts of the window's width free of the picture, for what the app
  /// draws beside it. The picture has the rest as if that were the window: its
  /// fit, its zoom and its subtitles go by it. [size], [draw] and [input] keep
  /// the whole window. It counts for all that is opened from then on, too, and
  /// what isn't named is zero.
  ///
  /// What `PlayerEngine.setSubtitleInsets` keeps free at the sides still counts
  /// from the edges of the window. Where both name a side, the larger one counts.
  Future<void> setPictureInsets({
    double leftFraction = 0,
    double rightFraction = 0,
  });
}

@immutable
sealed class OsdInput with ValueType {
  const OsdInput();
}

enum OsdKeyPhase { down, repeat, up }

/// A key or a mouse button. [name] is mpv's key name, such as `SPACE`,
/// `LEFT`, `MBTN_LEFT` or `WHEEL_UP`; for a letter of another script it is what
/// the same key types on a US keyboard. [text] is what the key types.
final class OsdKey extends OsdInput {
  const OsdKey(this.name, this.phase, {this.text});
  final String name;
  final OsdKeyPhase phase;
  final String? text;

  @override
  List<Object?> get fields => [name, phase, text];
}

/// The viewer pasted [text] from the clipboard. The paste shortcut itself
/// sends no [OsdKey].
final class OsdPaste extends OsdInput {
  const OsdPaste(this.text);
  final String text;

  @override
  List<Object?> get fields => [text];
}

/// The pointer is at [x], [y], in the pixels of [EngineOsd.size]. While a button
/// is down it can be outside of them.
final class OsdPointerMove extends OsdInput {
  const OsdPointerMove(this.x, this.y);
  final double x;
  final double y;

  @override
  List<Object?> get fields => [x, y];
}

final class OsdPointerLeave extends OsdInput {
  const OsdPointerLeave();

  @override
  List<Object?> get fields => const [];
}
