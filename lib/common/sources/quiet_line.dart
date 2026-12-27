/// The one line under a name, "4K · 6.4 GB · VidBay", as data: plain Dart, so
/// that the player's controls on mpv's screen say the same as the app's own
/// window (`test/architecture/source_data_test.dart` checks it).
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;

/// Facts beside each other, with a dot between two of them: what is wrong comes
/// first, then what people choose by, and at the end what a narrow panel may cut.
@immutable
final class QuietLine {
  const QuietLine(this.parts, {this.isGood = false, this.most = 1});

  static const String between = ' · ';

  final List<QuietPart> parts;

  /// Whether a green dot stands ahead of it: the link answered. A colour says it to
  /// the eye alone, so who draws it says the word to a screen reader.
  final bool isGood;

  /// How many lines it may take at the normal text size.
  final int most;

  bool get isEmpty => parts.isEmpty && !isGood;

  String get text => parts.map((part) => part.text).join(between);

  @override
  bool operator ==(Object other) =>
      other is QuietLine &&
      other.isGood == isGood &&
      other.most == most &&
      listEquals(other.parts, parts);

  @override
  int get hashCode => Object.hash(isGood, most, Object.hashAll(parts));

  @override
  String toString() => 'QuietLine(${isGood ? '● ' : ''}$text)';
}

/// One fact of a [QuietLine].
@immutable
final class QuietPart {
  const QuietPart(this.text, {this.tone = QuietTone.quiet});

  final String text;
  final QuietTone tone;

  @override
  bool operator ==(Object other) =>
      other is QuietPart && other.text == text && other.tone == tone;

  @override
  int get hashCode => Object.hash(text, tone);

  @override
  String toString() => 'QuietPart($text, ${tone.name})';
}

enum QuietTone {
  /// As the rest of the line: "6.4 GB".
  quiet,

  /// What people choose by, as strong as the name: "4K".
  strong,

  /// What went wrong.
  bad,
}
