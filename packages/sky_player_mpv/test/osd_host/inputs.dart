import 'dart:convert';

import 'package:sky_player_mpv/src/client/mpv_event.dart';
import 'package:sky_player_mpv/src/osd_host/viewer_keyboard.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// An input in words, so that a failing test says what came: `down f "f"`,
/// `up f`, `paste "Hollow Peak"`, `move 10,20`, `leave`.
String words(OsdInput input) => switch (input) {
  OsdKey(:final name, :final phase, text: null) => '${phase.name} $name',
  OsdKey(:final name, :final phase, :final text?) =>
    '${phase.name} $name "$text"',
  OsdPaste(:final text) => 'paste "$text"',
  OsdPointerMove(:final x, :final y) =>
    'move ${x.toStringAsFixed(0)},${y.toStringAsFixed(0)}',
  OsdPointerLeave() => 'leave',
};

/// What mpv tells of a key or a button, in the words a real one uses.
MpvClientMessage told(
  String state,
  String name, {
  String binding = 'sky-key',
  String text = '',
  Map<String, Object>? place,
}) => MpvClientMessage([
  'key-binding',
  binding,
  state,
  name,
  text,
  '1.000000',
  if (place == null) '' else jsonEncode(place),
]);

/// A value of mpv's `mouse-pos`. A finger never hovers.
Map<String, Object> place(int x, int y, {bool hover = true}) => {
  'x': x,
  'y': y,
  'hover': hover,
};

/// A keyboard whose dead keys are [accents].
final class FakeKeyboard implements ViewerKeyboard {
  const FakeKeyboard(
    this.accents, {
    this.wholeTexts = const {},
    this.usKeys = const {},
  });

  final String accents;

  /// By the last character: what the key that is down types.
  final Map<String, String> wholeTexts;
  final Map<String, String> usKeys;

  @override
  bool isDead(String accent) => accents.contains(accent);

  @override
  String? wholeText(String character) => wholeTexts[character];

  @override
  String? usKeyOf(String text) => usKeys[text];
}

const german = FakeKeyboard('´`^');
