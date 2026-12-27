// The grapheme clusters, `characters`, come through the widgets library.
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:nightfall/nightfall.dart' show NfLetterGrid;

/// The action row of the kit's letter grid, left to right, by its keys' stops'
/// last parts: Space over the first three columns, then one key to a column
/// (plan 3I, STV1).
const List<String> _actions = ['space', 'backspace', 'clear', 'keyboard'];

/// The Search key, which has the row under the action keys to itself.
const String _submit = 'submit';

/// The row of the grid that holds the action keys, under the letters.
final int _actionRow = NfLetterGrid.letterRows.length;

/// Where the key [key] lies on the grid: its row, and the column that a press
/// of Up from it lands in. Space spans the first three columns and leads to
/// the second, as Up from it lands on 6, and Search spans all six and leads to
/// Backspace's, the fourth. [name] names the argument in the error a name that
/// is no key's throws.
({int row, int column}) _place(String key, String name) {
  if (_typed(key)) {
    const rows = NfLetterGrid.letterRows;
    for (var row = 0; row < rows.length; row++) {
      final column = rows[row].indexOf(key);
      if (column >= 0) return (row: row, column: column);
    }
  }
  final action = _actions.indexOf(key);
  if (action >= 0) {
    return (row: _actionRow, column: action == 0 ? 1 : action + 2);
  }
  if (key == _submit) return (row: _actionRow + 1, column: 3);
  // The error shows the name, in quotes, after its message.
  throw ArgumentError.value(
    key,
    name,
    'is no key of the letter grid: a key is a letter from a to z, a digit, '
    '${_actions.join(', ')} or $_submit',
  );
}

/// Whether [character] has a key of its own on the grid: a letter from a to z
/// or a digit.
bool _typed(String character) =>
    character.length == 1 &&
    NfLetterGrid.letterRows.any((row) => row.contains(character));

/// The place in the action row, left to right, of the key in the column
/// [column]: Space in the first three, then one key to each.
int _actionIn(int column) => column <= 2 ? 0 : column - 2;

/// The presses that move focus on the kit's letter grid, `NfLetterGrid`, from
/// the key [from] to the key [to], as `press` takes them: Up or Down first
/// (`U`, `D`), then Left or Right (`L`, `R`), by `NfLetterGrid.letterRows`.
///
/// A key is named as its stop's last part: a letter or a digit, or `space`,
/// `backspace`, `clear`, `keyboard` or `submit`. Another name throws an
/// [ArgumentError] naming it.
///
/// The action row's columns are Space's, the first three, then Backspace's,
/// Clear's and Keyboard's, so Space is one Left of Backspace. Up from Space
/// lands on 6, the second column's key; Down from 5, 6 or 7 lands on Space, and
/// from 8, 9 or 0 on the key under each. Search has the row under them to
/// itself: Down from any of them lands on it, and Up from it on Backspace. That
/// is the grid's own geometry, which the focus engine's band and beam rules
/// move by, in either text direction: the grid lays itself out left to right.
/// The path assumes a Keyboard key that can take focus, which a grid with no
/// `onKeyboard` lacks.
///
/// A key to itself is no press: an empty string.
String letterGridPath(String from, String to) {
  final start = _place(from, 'from');
  final end = _place(to, 'to');
  final presses = StringBuffer();
  final down = end.row - start.row;
  presses.write((down < 0 ? 'U' : 'D') * down.abs());
  final int across;
  if (end.row < _actionRow) {
    // Up or Down keeps the column that the first press lands in.
    across = end.column - start.column;
  } else if (end.row == _actionRow) {
    // In the action row, keys are counted along it, from the one that Down or
    // Up landed on, or from the start's own.
    across = _actions.indexOf(to) - _actionIn(start.column);
  } else {
    // Search is all its row.
    across = 0;
  }
  presses.write((across < 0 ? 'L' : 'R') * across.abs());
  return presses.toString();
}

/// The presses that type [text] on the kit's letter grid, `NfLetterGrid`,
/// from focus on the key [from], as `press` takes them: for each character in
/// turn, [letterGridPath] to its key from the one before, then `O`, OK, which
/// types it. Focus ends on the last character's key.
///
/// A space is typed by Space's key, and a letter from a to z or a digit by its
/// own. Any other character, a capital included, throws an [ArgumentError]
/// naming it, and so does a [from] that names no key, so a test learns of it
/// before it sends a press. The grid has lower case alone: a test types a
/// text lower-cased.
String letterGridPresses(String text, {String from = 'a'}) {
  _place(from, 'from');
  final presses = StringBuffer();
  var at = from;
  for (final character in text.characters) {
    if (character != ' ' && !_typed(character)) {
      throw ArgumentError.value(
        text,
        'text',
        'holds "$character", which no key of the letter grid types: it '
            'types a to z, 0 to 9 and a space',
      );
    }
    final key = character == ' ' ? 'space' : character;
    presses
      ..write(letterGridPath(at, key))
      ..write('O');
    at = key;
  }
  return presses.toString();
}
