/// JSON gone through as text (plan 6C-1): where a value stands in it, an
/// object's members and a list's elements, none of it made into a tree. A
/// plugin list of some megabytes takes many times its size as one tree; gone
/// through here, one entry of it at a time is cut out and decoded.
///
/// It reads what `jsonDecode` reads and refuses, with a [FormatException],
/// what that refuses, to the character: a comma too many, a number such as
/// `01`, a raw line break in a text, or anything after the value.
///
/// Every function is one scan over what it is given, in time that grows with
/// its length alone, and none calls itself: how deeply an answer is nested
/// costs a bit a level, never the stack.
library;

import 'dart:convert';
import 'dart:typed_data';

/// Where a value stands in a JSON text: from [start], its first character, to
/// just before [end].
typedef JsonSpan = ({int start, int end});

/// The deepest a manifest or a plugin list that is fetched may nest. An entry
/// of a list nests three or four deep; `jsonEncode` looks for a loop at every
/// level through all the levels above it, so 8 MiB nested some thousands deep
/// would keep a build, and everyone waiting for it, for many seconds.
const int kCatalogMaxJsonDepth = 64;

/// A text that is JSON, and nests deeper than it may.
final class JsonTooDeep implements Exception {
  const JsonTooDeep();

  @override
  String toString() => 'the JSON is nested too deep';
}

/// Where the one value [text] is stands in it, the spaces around it left out.
/// Throws a [FormatException] when [text] is no JSON, and [JsonTooDeep] when
/// it is and nests deeper than [maxDepth], an empty list or object counting
/// nothing.
///
/// It reads all of [text], so a text it answers for is JSON to its end: the
/// spans of its parts can then be cut out and decoded without a throw.
JsonSpan jsonValueIn(String text, {int? maxDepth}) {
  final open = _Open();
  final start = _afterSpaces(text, 0);
  final end = _valueEnd(text, start, open);
  if (_afterSpaces(text, end) != text.length) _refuse();
  if (maxDepth != null && open.deepest > maxDepth) throw const JsonTooDeep();
  return (start: start, end: end);
}

/// Whether the value at [span] of [text] is an object.
bool isJsonObject(String text, JsonSpan span) =>
    text.codeUnitAt(span.start) == _openObject;

/// Whether the value at [span] of [text] is a list.
bool isJsonList(String text, JsonSpan span) =>
    text.codeUnitAt(span.start) == _openList;

/// The members of the object at [object] of [text], each name with where its
/// value stands. Of a name given twice the last value counts, as in the map
/// `jsonDecode` makes; none when the value there is no object.
///
/// It keeps every name, so it is for an object of a known, small shape: a
/// listing, or one list of it.
Map<String, JsonSpan> jsonMembersIn(String text, JsonSpan object) {
  final members = <String, JsonSpan>{};
  if (!isJsonObject(text, object)) return members;
  var i = _afterSpaces(text, object.start + 1);
  if (_unitAt(text, i) == _closeObject) return members;
  while (true) {
    final nameEnd = _textEnd(text, i);
    // A name may be written with escapes: `"\u0075rl"` is `url`.
    final name = jsonDecode(text.substring(i, nameEnd)) as String;
    final start = _afterSpaces(text, _afterColon(text, nameEnd));
    final end = _valueEnd(text, start, _Open());
    members[name] = (start: start, end: end);
    i = _afterSpaces(text, end);
    final unit = _unitAt(text, i);
    if (unit == _closeObject) return members;
    if (unit != _comma) _refuse();
    i = _afterSpaces(text, i + 1);
  }
}

/// Where each element of the list at [list] of [text] stands, in order, found
/// one at a time as they are asked for; none when the value there is no list.
Iterable<JsonSpan> jsonElementsIn(String text, JsonSpan list) sync* {
  if (!isJsonList(text, list)) return;
  var i = _afterSpaces(text, list.start + 1);
  if (_unitAt(text, i) == _closeList) return;
  while (true) {
    final end = _valueEnd(text, i, _Open());
    yield (start: i, end: end);
    i = _afterSpaces(text, end);
    final unit = _unitAt(text, i);
    if (unit == _closeList) return;
    if (unit != _comma) _refuse();
    i = _afterSpaces(text, i + 1);
  }
}

/// The value at [span] of [text], decoded.
Object? jsonDecodeAt(String text, JsonSpan span) =>
    jsonDecode(text.substring(span.start, span.end));

const int _quote = 0x22;
const int _comma = 0x2C;
const int _minus = 0x2D;
const int _colon = 0x3A;
const int _openList = 0x5B;
const int _backslash = 0x5C;
const int _closeList = 0x5D;
const int _openObject = 0x7B;
const int _closeObject = 0x7D;

/// The text ended, where one more character was looked for.
const int _none = -1;

Never _refuse() => throw const FormatException('the text is not JSON');

int _unitAt(String text, int i) => i < text.length ? text.codeUnitAt(i) : _none;

/// The first place from [i] on that holds no JSON space.
int _afterSpaces(String text, int i) {
  final n = text.length;
  var at = i;
  while (at < n) {
    final unit = text.codeUnitAt(at);
    if (unit != 0x20 && unit != 0x0A && unit != 0x0D && unit != 0x09) break;
    at++;
  }
  return at;
}

/// Past the colon that follows a member's name, whose text ends at [i].
int _afterColon(String text, int i) {
  final at = _afterSpaces(text, i);
  if (_unitAt(text, at) != _colon) _refuse();
  return at + 1;
}

/// Where the value that starts at [start] ends. What holds it, its brackets
/// still open, is kept in [open], empty at first, not on the stack.
int _valueEnd(String text, int start, _Open open) {
  var i = start;
  while (true) {
    // A value starts at i.
    final unit = _unitAt(text, i);
    if (unit == _openObject) {
      i = _afterSpaces(text, i + 1);
      if (_unitAt(text, i) != _closeObject) {
        open.push(object: true);
        i = _afterSpaces(text, _afterColon(text, _textEnd(text, i)));
        continue;
      }
      i++;
    } else if (unit == _openList) {
      i = _afterSpaces(text, i + 1);
      if (_unitAt(text, i) != _closeList) {
        open.push(object: false);
        continue;
      }
      i++;
    } else if (unit == _quote) {
      i = _textEnd(text, i);
    } else if (unit == _minus || _isDigit(unit)) {
      i = _numberEnd(text, i);
    } else if (text.startsWith('true', i) || text.startsWith('null', i)) {
      i += 4;
    } else if (text.startsWith('false', i)) {
      i += 5;
    } else {
      _refuse();
    }
    // A value ended before i: on to the next one, or out of what it closes.
    while (true) {
      if (open.isEmpty) return i;
      i = _afterSpaces(text, i);
      final after = _unitAt(text, i);
      if (after == _comma) {
        i = _afterSpaces(text, i + 1);
        if (open.inObject) {
          i = _afterSpaces(text, _afterColon(text, _textEnd(text, i)));
        }
        break;
      }
      if (after != (open.inObject ? _closeObject : _closeList)) _refuse();
      open.pop();
      i++;
    }
  }
}

/// Where the text in quotes that starts at [start] ends, its last quote
/// included.
int _textEnd(String text, int start) {
  if (_unitAt(text, start) != _quote) _refuse();
  final n = text.length;
  var i = start + 1;
  while (i < n) {
    final unit = text.codeUnitAt(i++);
    if (unit == _quote) return i;
    if (unit < 0x20) _refuse();
    if (unit != _backslash) continue;
    switch (_unitAt(text, i++)) {
      case 0x62 || 0x66 || 0x6E || 0x72 || 0x74: // b f n r t
      case _quote || _backslash || 0x2F:
        break;
      case 0x75: // u, and four hex digits
        for (final last = i + 4; i < last; i++) {
          if (!_isHexDigit(_unitAt(text, i))) _refuse();
        }
      default:
        _refuse();
    }
  }
  _refuse();
}

/// Where the number that starts at [start] ends: a minus or none, a whole
/// part with no zero before it, then a fraction and an exponent, or none.
int _numberEnd(String text, int start) {
  var i = start;
  if (_unitAt(text, i) == _minus) i++;
  if (_unitAt(text, i) == 0x30) {
    i++;
    if (_isDigit(_unitAt(text, i))) _refuse();
  } else {
    i = _digitsEnd(text, i);
  }
  if (_unitAt(text, i) == 0x2E) i = _digitsEnd(text, i + 1);
  final unit = _unitAt(text, i);
  if (unit == 0x65 || unit == 0x45) {
    i++;
    final sign = _unitAt(text, i);
    if (sign == _minus || sign == 0x2B) i++;
    i = _digitsEnd(text, i);
  }
  return i;
}

/// Where the digits from [start] on end: one at the least.
int _digitsEnd(String text, int start) {
  var i = start;
  while (_isDigit(_unitAt(text, i))) {
    i++;
  }
  if (i == start) _refuse();
  return i;
}

bool _isDigit(int unit) => unit >= 0x30 && unit <= 0x39;

bool _isHexDigit(int unit) =>
    _isDigit(unit) || (unit | 0x20) >= 0x61 && (unit | 0x20) <= 0x66;

/// The objects and lists still open around a place in a text, a bit each.
final class _Open {
  /// Made at the first level that needs more: most values nest no deeper.
  Uint32List _bits = Uint32List(1);
  int _depth = 0;

  /// The most that were open at once. One with nothing in it isn't opened.
  int deepest = 0;

  bool get isEmpty => _depth == 0;

  /// Whether the innermost one is an object.
  bool get inObject {
    final at = _depth - 1;
    return _bits[at >> 5] & (1 << (at & 31)) != 0;
  }

  void push({required bool object}) {
    final at = _depth++;
    if (_depth > deepest) deepest = _depth;
    if (at >> 5 == _bits.length) {
      _bits = Uint32List(_bits.length * 2)..setAll(0, _bits);
    }
    if (object) {
      _bits[at >> 5] |= 1 << (at & 31);
    } else {
      _bits[at >> 5] &= ~(1 << (at & 31));
    }
  }

  void pop() => _depth--;
}
