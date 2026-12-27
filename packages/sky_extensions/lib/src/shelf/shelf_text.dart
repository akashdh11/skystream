/// How a shelf takes a stranger's text (plan 6C-4): cut to a fair length on
/// whole characters, without what would draw outside its place, and in a time
/// the length of the text can't stretch.
library;

import 'package:flutter/widgets.dart' show StringCharacters;

/// How many code units of a text are looked at for each character that is
/// kept: a family's emoji takes 11, and a text of nothing but control
/// characters ends here.
const int _unitsRead = 16;

/// How many code units one character may take.
const int _unitsOfOne = 32;

/// How many marks one letter may carry of those that go on any letter, and of
/// those of a script of its own. A tower of them is one character however high
/// it is, and draws over the lines around it.
const int _generalMarks = 3;
const int _scriptMarks = 8;

/// How many characters of an extension's own words are shown, where it says why
/// it failed.
const int failureWordsLength = 160;

/// [text] as a row shows it: at most [max] characters of it, each whole, on
/// one line. Control characters and line ends are spaces, runs of spaces are
/// one, the characters that turn the direction of what follows them are left
/// out, for they would turn the row's own words too, and so are the marks a
/// letter has too many of. Null when nothing is left, or when it is no text at
/// all.
String? shelfText(Object? text, {required int max}) {
  if (text is! String) return null;
  final limit = max * _unitsRead;
  final head = text.length > limit ? text.substring(0, limit) : text;
  final kept = StringBuffer();
  var count = 0;
  var space = false;
  for (final character in head.characters) {
    final unit = character.codeUnitAt(0);
    if (_isBlank(unit)) {
      space = count > 0;
      continue;
    }
    if (_isHalf(character)) continue;
    final shown = _withFewMarks(_withoutTurns(character));
    if (shown.isEmpty || shown.length > _unitsOfOne) continue;
    if (space) {
      if (count + 1 >= max) break;
      kept.write(' ');
      count++;
      space = false;
    }
    kept.write(shown);
    if (++count >= max) break;
  }
  return count == 0 ? null : kept.toString();
}

/// The texts of [value], a list of them or one alone: at most [most], each
/// cut to [max] characters, each once.
List<String> shelfTexts(Object? value, {required int most, required int max}) {
  final texts = <String>{};
  // A list of a hundred thousand things that are no text ends too.
  final given = value is Iterable<Object?> ? value.take(most * 8) : [value];
  for (final one in given) {
    if (shelfText(one, max: max) case final text?) texts.add(text);
    if (texts.length >= most) break;
  }
  return List.unmodifiable(texts);
}

/// The picture's address [value] is: of the web, and of a length an address
/// has. Null for any other, a `file:` or a `data:` one above all.
String? shelfIcon(Object? value) {
  if (value is! String || value.length > 2048) return null;
  final url = Uri.tryParse(value.trim());
  if (url == null || !(url.isScheme('https') || url.isScheme('http'))) {
    return null;
  }
  return url.host.isEmpty ? null : url.toString();
}

/// Spaces, line ends and control characters.
bool _isBlank(int unit) =>
    unit <= 0x20 ||
    (unit >= 0x7F && unit <= 0xA0) ||
    unit == 0x2028 ||
    unit == 0x2029 ||
    unit == 0x3000;

/// Half of a surrogate pair, which no font draws: the cut at the head's end
/// may leave one, and a stranger may write one.
bool _isHalf(String character) =>
    character.length == 1 && (character.codeUnitAt(0) & 0xF800) == 0xD800;

/// [character] without the marks that turn the direction of a text.
String _withoutTurns(String character) {
  if (!character.codeUnits.any(_turns)) return character;
  return String.fromCharCodes(character.codeUnits.where((u) => !_turns(u)));
}

bool _turns(int unit) =>
    unit == 0x061C ||
    unit == 0x200E ||
    unit == 0x200F ||
    unit == 0xFEFF ||
    unit == 0x200B ||
    (unit >= 0x202A && unit <= 0x202E) ||
    (unit >= 0x2060 && unit <= 0x206F);

/// [character] with as many marks on each letter of it as a letter may carry,
/// the first ones. A character can have more than one letter: Hindi and Kannada
/// join them. What only joins or shapes is no letter, so no mark behind it is
/// counted anew.
String _withFewMarks(String character) {
  // The most common ones by far, and too short to have too many.
  if (character.length <= _generalMarks) return character;
  final kept = StringBuffer();
  var general = 0;
  var script = 0;
  for (final rune in character.runes) {
    if (_isGeneralMark(rune)) {
      if (++general > _generalMarks) continue;
    } else {
      final one = String.fromCharCode(rune);
      if (_mark.hasMatch(one)) {
        if (++script > _scriptMarks) continue;
      } else if (!_joins.hasMatch(one)) {
        general = script = 0;
      }
    }
    kept.writeCharCode(rune);
  }
  return kept.toString();
}

/// The blocks of the marks that go on any letter.
bool _isGeneralMark(int rune) =>
    (rune >= 0x0300 && rune <= 0x036F) ||
    (rune >= 0x1AB0 && rune <= 0x1AFF) ||
    (rune >= 0x1DC0 && rune <= 0x1DFF) ||
    (rune >= 0x20D0 && rune <= 0x20FF) ||
    (rune >= 0xFE20 && rune <= 0xFE2F);

final RegExp _mark = RegExp(r'\p{M}', unicode: true);
final RegExp _joins = RegExp(r'\p{Cf}', unicode: true);
