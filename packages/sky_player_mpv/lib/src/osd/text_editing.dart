import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'ass.dart';
import 'scene.dart';

/// A line of text while somebody types it. What changes nothing answers with
/// the same object.
@immutable
final class OsdTextEditing {
  const OsdTextEditing(this.text, this.caret);

  /// What [field] shows: its text on one line, and its caret in that.
  factory OsdTextEditing.of(OsdTextField field) {
    final caret = field.caret.clamp(0, field.text.length);
    return OsdTextEditing(
      plainLine(field.text),
      plainLine(field.text.substring(0, caret)).length,
    );
  }

  /// How many characters somebody can type or paste: as many as a watch party's
  /// message has. Nobody searches for more, and the whole line is measured and
  /// drawn again with every key.
  static const longest = 300;

  /// How much of a paste is looked at. The clipboard can hold a book.
  static const _mostPasted = 20 * longest;

  final String text;

  /// How many code units of [text] lie before the caret.
  final int caret;

  /// With [typed] at the caret. A paste of several lines becomes one.
  OsdTextEditing insert(String typed) {
    final room = math.max(0, longest - text.characters.length);
    final looked = typed.length > _mostPasted
        ? typed.substring(0, _mostPasted)
        : typed;
    final added = _onOneLine(looked).characters.take(room).string;
    if (added.isEmpty) return this;
    return OsdTextEditing(
      text.replaceRange(caret, caret, added),
      caret + added.length,
    );
  }

  static String _onOneLine(String text) {
    final plain = plainText(text);
    if (!plain.contains('\n')) return plain;
    final lines = plain.split('\n').map((line) => line.trim());
    return lines.where((line) => line.isNotEmpty).join(' ');
  }

  OsdTextEditing backspace() {
    if (caret == 0) return this;
    final before = text.substring(0, caret).characters.skipLast(1).string;
    return OsdTextEditing(before + text.substring(caret), before.length);
  }

  OsdTextEditing delete() {
    if (caret == text.length) return this;
    final after = text.substring(caret).characters.skip(1).string;
    return OsdTextEditing(text.substring(0, caret) + after, caret);
  }

  OsdTextEditing moveTo(int caret) =>
      caret == this.caret ? this : OsdTextEditing(text, caret);

  /// The caret one character or word further [right] or left on the screen,
  /// whichever way the text runs there. [xAt] says how far right the caret
  /// stands with that many code units before it.
  OsdTextEditing step(
    double Function(int caret) xAt, {
    required bool right,
    bool byWord = false,
  }) {
    final from = xAt(caret);
    int? next;
    var nearest = double.infinity;
    for (final place in byWord ? _words() : _places()) {
      final distance = right ? xAt(place) - from : from - xAt(place);
      if (distance < _same) continue;
      // Where Hebrew and English meet, two places are at the same spot. The
      // one that goes on from here is the nearer one in the text.
      if (distance < nearest - _same ||
          distance < nearest + _same &&
              (place - caret).abs() < (next! - caret).abs()) {
        next = place;
        nearest = distance;
      }
    }
    // An end of the text can be at the same spot as the last place before it.
    next ??= [
      text.length,
      0,
    ].firstWhere((end) => (xAt(end) - from).abs() < _same, orElse: () => caret);
    return moveTo(next);
  }

  /// The caret where a click at [x] puts it.
  OsdTextEditing nearest(double x, double Function(int caret) xAt) {
    var best = caret;
    var nearest = double.infinity;
    for (final place in _places()) {
      final distance = (xAt(place) - x).abs();
      if (distance < nearest + _same) {
        best = place;
        nearest = distance;
      }
    }
    return moveTo(best);
  }

  /// Two places less than this apart are at the same spot.
  static const _same = 0.01;

  /// Where the caret can stand: between two characters, and at both ends.
  List<int> _places() {
    final places = [0];
    for (final character in text.characters) {
      places.add(places.last + character.length);
    }
    return places;
  }

  /// The start of each word, and both ends.
  Iterable<int> _words() => _places().where(
    (place) =>
        place == 0 ||
        place == text.length ||
        text[place - 1] == ' ' && text[place] != ' ',
  );
}
