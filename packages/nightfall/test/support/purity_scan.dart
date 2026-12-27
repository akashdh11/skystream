import 'dart:io';
import 'dart:math' as math;

// The purity scan of kit and overlay code (1C-5), which `kit_purity_test.dart`
// runs over `lib/src/kit` and `lib/src/overlays` and tests on samples: a lexer
// and the rules over what it reads. It lives here so that the test file holds
// the tests (1C-5 review).

// The scan. It reads the source as Dart does: comments and the insides of
// strings are not code, an interpolation is, and a string is either text for a
// person to read or a name the program looks up (a key, an id, a path).

/// The one file that may spell `Icons.`: the glyph catalogue.
const String _iconCatalogue = 'lib/src/kit/icons/nf_icons.dart';

/// What kit and overlay code may not write, and what to write instead.
final List<({RegExp pattern, String advice})> _codeRules = [
  (
    // A hexadecimal literal, Color(0xFF000000), or a decimal one,
    // Color(4278190080).
    pattern: RegExp(r'\bColor\(\s*\d'),
    advice: 'is a colour literal; take the colour from context.nf.colors',
  ),
  (
    pattern: RegExp(r'\b(?:HSLColor|HSVColor)\.'),
    advice: 'is a colour made from numbers; take it from context.nf.colors',
  ),
  (
    pattern: RegExp(r'\bColor\.fromARGB\('),
    advice: 'is a colour literal; take the colour from context.nf.colors',
  ),
  (
    pattern: RegExp(r'\bColor\.fromRGBO\('),
    advice: 'is a colour literal; take the colour from context.nf.colors',
  ),
  (
    pattern: RegExp(r'\bColor\.from\('),
    advice: 'is a colour literal; take the colour from context.nf.colors',
  ),
  (
    pattern: RegExp(r'\bColors\.(?!transparent\b)\w+'),
    advice:
        'is a colour literal; take the colour from context.nf.colors '
        '(Colors.transparent alone is allowed)',
  ),
  (
    pattern: RegExp(r'\bEdgeInsets\.only\('),
    advice: 'is left to right only; use EdgeInsetsDirectional.only',
  ),
  (
    pattern: RegExp(r'\bEdgeInsets\.fromLTRB\('),
    advice: 'is left to right only; use EdgeInsetsDirectional.fromSTEB',
  ),
  (
    pattern: RegExp(r'\bBorderRadius\.only\('),
    advice: 'is left to right only; use BorderRadiusDirectional.only',
  ),
  (
    pattern: RegExp(r'\bBorderRadius\.horizontal\('),
    advice: 'is left to right only; use BorderRadiusDirectional.horizontal',
  ),
  (
    pattern: RegExp(r'\bAlignment\.\w*(?:Left|Right)\b'),
    advice: 'is left to right only; use AlignmentDirectional',
  ),
  (
    pattern: RegExp(r'\bTextAlign\.(?:left|right)\b'),
    advice: 'is left to right only; use TextAlign.start or TextAlign.end',
  ),
  (
    pattern: RegExp(r'\bMediaQuery\.of\('),
    advice: 'rebuilds on every change; use MediaQuery.sizeOf and its siblings',
  ),
];

final RegExp _icons = RegExp(r'\bIcons\.');

/// The calls that draw a hairline, which name its width: with none, Flutter's
/// 1 dp stands in for a token (1C Ruling 163).
final RegExp _hairlineCall = RegExp(r'\b(?:Border\.all|BorderSide)\s*\(');
final RegExp _width = RegExp(r'^\s*width\s*:');

/// The calls whose `left:` or `right:` argument reads left and right: a
/// `Positioned`, and a `Border` with a side of its own.
final List<({RegExp call, String advice})> _sidedCalls = [
  (
    call: RegExp(r'\bPositioned\s*\('),
    advice:
        'Positioned(left: or right:) is left to right only; '
        'use PositionedDirectional',
  ),
  (
    call: RegExp(r'\bBorder\s*\('),
    advice:
        'Border(left: or right:) is left to right only; use BorderDirectional',
  ),
];
final RegExp _leftOrRight = RegExp(r'^\s*(?:left|right)\s*:');

/// An argument that names a left or a right side or corner: what a shorthand
/// `.only(` would pass to `EdgeInsets.only` or `BorderRadius.only`.
final RegExp _leftOrRightCorner = RegExp(
  r'^\s*(?:left|right|topLeft|topRight|bottomLeft|bottomRight)\s*:',
);

/// Dart's dot shorthands of the banned names: a leading dot where the context
/// knows the type, `.only(left: 8)`, `.centerLeft`, `.left`, `.fromARGB(`.
/// Rule 49 has every kit name written with its class; these are the shorthands
/// that would also hide a left or a right, or a raw colour, from the rules
/// above (1C-5 review).
///
/// Each names the types whose shorthand it is ([owners]): where the code names
/// the type of what it sets, as a typed declaration does (`AxisDirection d =
/// .left`), and names another, it is that type's and no banned one. A TextAlign
/// is set by name, `textAlign:`, so a `.left` or a `.right` passed by position,
/// `DirectionalFocusIntent(.left)`, is another type's too ([byName]) (1C Ruling
/// 163).
final List<
  ({
    RegExp pattern,
    bool Function(String args)? when,
    Set<String> owners,
    bool byName,
    String advice,
  })
>
_shorthands = [
  (
    pattern: RegExp(r'\.only\s*\('),
    when: (args) => _names(args, _leftOrRightCorner),
    owners: _insetsAndRadii,
    byName: false,
    advice:
        'with a left or a right is a shorthand that reads left and right; '
        'write EdgeInsetsDirectional.only or BorderRadiusDirectional.only',
  ),
  (
    pattern: RegExp(r'\.horizontal\s*\('),
    when: (args) => _names(args, _leftOrRight),
    owners: {'BorderRadius', 'BorderRadiusGeometry'},
    byName: false,
    advice:
        'with a left or a right is a shorthand that reads left and right; '
        'write BorderRadiusDirectional.horizontal',
  ),
  (
    pattern: RegExp(r'\.fromLTRB\s*\('),
    when: null,
    owners: {'EdgeInsets', 'EdgeInsetsGeometry'},
    byName: false,
    advice:
        'is a shorthand that reads left and right; write '
        'EdgeInsetsDirectional.fromSTEB',
  ),
  (
    pattern: RegExp(r'\.(?:from|fromARGB|fromRGBO)\s*\('),
    when: null,
    owners: {'Color'},
    byName: false,
    advice:
        'is a shorthand of a colour literal; take the colour from '
        'context.nf.colors',
  ),
  (
    pattern: RegExp(r'\.\w*(?:Left|Right)\b'),
    when: null,
    owners: {'Alignment', 'AlignmentGeometry', 'FractionalOffset'},
    byName: false,
    advice:
        'is a shorthand of an Alignment that reads left and right; write '
        'AlignmentDirectional',
  ),
  (
    pattern: RegExp(r'\.(?:left|right)\b'),
    when: null,
    owners: {'TextAlign'},
    byName: true,
    advice:
        'is a shorthand that reads left and right, of TextAlign.left or '
        '.right; write TextAlign.start or TextAlign.end',
  ),
];

/// The types whose `.only(` takes a left or a right.
const Set<String> _insetsAndRadii = {
  'EdgeInsets',
  'EdgeInsetsGeometry',
  'BorderRadius',
  'BorderRadiusGeometry',
};

/// Words after which a leading dot starts an expression: `const .only(` among
/// them (1C Ruling 163).
const Set<String> _expressionKeywords = {
  'return',
  'case',
  'yield',
  'await',
  'else',
  'in',
  'is',
  'as',
  'const',
};

/// Words that name no type where a type would stand before a declared name:
/// `final x = .left` declares no type the scan could read.
const Set<String> _notTypes = {
  'final',
  'var',
  'const',
  'late',
  'required',
  'covariant',
  'static',
  'external',
  'return',
  'case',
  'yield',
  'await',
  'else',
  'in',
  'is',
  'as',
};

/// Words before a parenthesis that is no call's.
const Set<String> _notCalls = {'if', 'while', 'for', 'switch', 'catch'};
final RegExp _messageCall = RegExp(
  r'\b(?:FlutterError(?:\.fromParts)?|ErrorSummary|ErrorDescription|ErrorHint|'
  r'describeElement|describeWidget|describeOwnershipChain|assert)\s*\(',
);
final RegExp _debugLabel = RegExp(r'\bdebugLabel\s*:\s*$');

/// A word of letters: letters, with an apostrophe or a hyphen inside, and
/// punctuation at either end. A key, an id, a path or a URI is not one.
final RegExp _word = RegExp(
  r"^[^\p{L}\p{M}\s]*[\p{L}\p{M}]+(?:['’-][\p{L}\p{M}]+)*[^\p{L}\p{M}\s]*$",
  unicode: true,
);

/// Everything in [source] that kit or overlay code may not do, one finding for
/// each match, as `path:line: what`.
///
/// Banned are raw colours (a `Color(` of a number, hexadecimal or decimal,
/// `Color.fromARGB(`, `Color.fromRGBO(`, `Color.from(`, `HSLColor.`,
/// `HSVColor.` and every `Colors.` but `Colors.transparent`); geometry that
/// reads left and right and not start and end (`EdgeInsets.only(` and
/// `.fromLTRB(`, `BorderRadius.only(` and `.horizontal(`, an `Alignment.` name
/// with Left or Right in it, `TextAlign.left` and `.right`, and a `Positioned(`
/// or a `Border(` call with a `left:` or `right:` argument); the dot shorthands
/// of those, `.only(left: 8)`, `.fromLTRB(`, `.horizontal(left: r)`,
/// `.centerLeft`, `.left`, `.right`, `.from(`, `.fromARGB(` and `.fromRGBO(`,
/// which are a leading dot and not a member access (`rect.left` is fine), after
/// a `const` too, and not where the code names their type as another, as
/// `AxisDirection d = .left` or `List<int> l = .from(x)` does, nor a `.left` or
/// a `.right` passed by position, `DirectionalFocusIntent(.left)`, since a
/// TextAlign is passed by name (1C Ruling 163); `MediaQuery.of(`; a
/// `Border.all(` or a `BorderSide(` that names no width, an implicit 1 dp
/// hairline (1C Ruling 163); `Icons.` anywhere but in the glyph catalogue; and
/// prose, a string with two or more words of letters once its interpolations
/// are taken out.
///
/// Comments are not read, and nor is the inside of a string. A string that
/// starts `nf.` is a key and is never prose. Prose is allowed as the message of
/// `FlutterError(`, `FlutterError.fromParts(`, `ErrorSummary(`,
/// `ErrorDescription(`, `ErrorHint(`, `describeElement(`, `describeWidget(`,
/// `describeOwnershipChain(` and `assert(`, which are the engine's own
/// diagnostic idiom, and as a `debugLabel:` argument. A `toString` body gets no
/// exemption: a kit class describes itself with `debugFillProperties`, or as
/// code reads, `Name(field: $value)`, whose words are glued to its punctuation
/// and so are no words of prose. `ArgumentError` and `StateError` messages are
/// prose too (1C Rulings 10 and 46). An exemption is a name and not the start
/// of one: `describeElements(` and `FlutterErrorDetails(` get none.
List<String> findPurityViolations(String path, String source) {
  final lexed = _Lexer(source).lex();
  final code = lexed.code;
  final found = <({int at, String what})>[];

  for (final rule in _codeRules) {
    for (final match in rule.pattern.allMatches(code)) {
      found.add((at: match.start, what: '${match[0]} ${rule.advice}'));
    }
  }
  if (!path.replaceAll(r'\', '/').endsWith(_iconCatalogue)) {
    for (final match in _icons.allMatches(code)) {
      found.add((
        at: match.start,
        what: 'Icons. belongs to nf_icons.dart alone; use NfIcons',
      ));
    }
  }
  for (final match in _hairlineCall.allMatches(code)) {
    final open = match.end - 1;
    if (!_names(code.substring(open + 1, _closingParen(code, open)), _width)) {
      found.add((
        at: match.start,
        what:
            '${match[0]!.trim()} with no width: is an implicit 1 dp; take the '
            'width from NfSizes (hairline, or a value of its own)',
      ));
    }
  }
  for (final sided in _sidedCalls) {
    for (final match in sided.call.allMatches(code)) {
      final open = match.end - 1;
      final args = code.substring(open + 1, _closingParen(code, open));
      if (_names(args, _leftOrRight)) {
        found.add((at: match.start, what: sided.advice));
      }
    }
  }
  for (final shorthand in _shorthands) {
    for (final match in shorthand.pattern.allMatches(code)) {
      if (!_isLeadingDot(code, match.start)) continue;
      // The code names the type, and it is another (1C Ruling 163).
      final type = _declaredType(code, match.start);
      if (type != null && !shorthand.owners.contains(type)) continue;
      if (shorthand.byName && _passedByPosition(code, match.start)) continue;
      final when = shorthand.when;
      if (when != null) {
        final open = match.end - 1;
        if (!when(code.substring(open + 1, _closingParen(code, open)))) {
          continue;
        }
      }
      found.add((
        at: match.start,
        what: '${match[0]!.trim()} ${shorthand.advice}',
      ));
    }
  }

  final messages = [
    for (final match in _messageCall.allMatches(code))
      (match.end - 1, _closingParen(code, match.end - 1)),
  ];
  for (var i = 0; i < lexed.strings.length; i++) {
    final string = lexed.strings[i];
    if (string.text.startsWith('nf.') || !_isProse(string.text)) continue;
    if (messages.any((m) => string.start > m.$1 && string.start < m.$2)) {
      continue;
    }
    if (_isDebugLabel(lexed, i)) continue;
    found.add((
      at: string.start,
      what: 'is prose; visible text arrives as a parameter',
    ));
  }

  found.sort((a, b) => a.at.compareTo(b.at));
  return [for (final f in found) '$path:${_lineOf(source, f.at)}: ${f.what}'];
}

/// The `.dart` files below each of [dirs] that exists, each folder's in order
/// of path. A folder that does not exist yet, as `lib/src/overlays` does not
/// until 1C-17, has none.
Iterable<File> dartFilesUnder(List<String> dirs) sync* {
  for (final dir in dirs) {
    final folder = Directory(dir);
    if (!folder.existsSync()) continue;
    yield* folder
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }
}

/// Whether [text], a string with its interpolations taken out, has two or more
/// words of letters.
bool _isProse(String text) =>
    text.split(RegExp(r'\s+')).where(_word.hasMatch).length >= 2;

/// Whether the string at [index], or the first of the strings written against
/// it with nothing but space between, is the value of a `debugLabel:`.
bool _isDebugLabel(_Lexed lexed, int index) {
  var first = index;
  while (first > 0 &&
      lexed.strings[first - 1].end <= lexed.strings[first].start &&
      lexed.code
          .substring(lexed.strings[first - 1].end, lexed.strings[first].start)
          .trim()
          .isEmpty) {
    first--;
  }
  final before = lexed.code.substring(0, lexed.strings[first].start);
  return _debugLabel.hasMatch(before);
}

/// Whether [args], the inside of a call, passes an argument that [name]
/// matches, `left:` say, to the call itself and not to one inside it.
bool _names(String args, RegExp name) {
  var depth = 0, from = 0;
  for (var i = 0; i <= args.length; i++) {
    final c = i < args.length ? args[i] : ',';
    if (c == '(' || c == '[' || c == '{') {
      depth++;
    } else if (c == ')' || c == ']' || c == '}') {
      depth--;
    } else if (c == ',' && depth == 0) {
      if (name.hasMatch(args.substring(from, i))) return true;
      from = i + 1;
    }
  }
  return false;
}

/// Whether the dot at [dot] in [code] is the leading dot of a shorthand, and
/// not the dot of a member access: what lies before it, past any space, is not
/// a name, a call or an index, a literal's end or a null check.
///
/// A cascade's and a spread's dots are not one. A `?` before it is a null-aware
/// access where it touches the dot, `a?.left`, and a conditional where it does
/// not, `c ? .left : .right`. A `>` is an arrow's, `=> .left`, or else it ends
/// a type's arguments, `List<int>.from(`. A keyword that starts an expression,
/// `return .left`, comes before one.
bool _isLeadingDot(String code, int dot) {
  if (dot > 0 && code.codeUnitAt(dot - 1) == _dot) return false;
  if (dot + 1 < code.length && code.codeUnitAt(dot + 1) == _dot) return false;
  var i = dot - 1;
  var spaced = false;
  while (i >= 0 && _isSpace(code.codeUnitAt(i))) {
    i--;
    spaced = true;
  }
  if (i < 0) return true;
  final c = code.codeUnitAt(i);
  if (_continuesIdentifier(c) || c == _dollar) {
    final word = RegExp(r'\w+$').firstMatch(code.substring(0, i + 1))?[0];
    return word != null && _expressionKeywords.contains(word);
  }
  if (c == _closeParen ||
      c == _closeBracket ||
      c == _closeBrace ||
      c == _singleQuote ||
      c == _doubleQuote ||
      c == _bang) {
    return false;
  }
  if (c == _question) return spaced;
  if (c == _greater) return i > 0 && code.codeUnitAt(i - 1) == _equals;
  return true;
}

bool _isSpace(int c) => c == _space || c == _lf || c == _cr || c == _tab;

/// The index of the last character at or before [i] in [code] that is not a
/// space, or -1.
int _skipSpaceBack(String code, int i) {
  while (i >= 0 && _isSpace(code.codeUnitAt(i))) {
    i--;
  }
  return i;
}

/// The index of the first character of the word that ends at [end], or [end]
/// plus 1 when no word ends there.
int _wordStart(String code, int end) {
  var i = end;
  while (i >= 0 && _continuesIdentifier(code.codeUnitAt(i))) {
    i--;
  }
  return i + 1;
}

/// Skips back over a `const` that ends at [i], and the space before it.
int _skipConstBack(String code, int i) {
  final start = _wordStart(code, i);
  return start <= i && code.substring(start, i + 1) == 'const'
      ? _skipSpaceBack(code, start - 1)
      : i;
}

/// The type a declaration names for the shorthand at [dot], as in
/// `AxisDirection d = .left`, `{TextAlign a = const .left}` or
/// `final List<int> l = .from(x)`: its last name, with no type arguments and
/// no `?`. Null when what the dot follows, past a `const`, is no `=` of a
/// declaration that names its type.
String? _declaredType(String code, int dot) {
  var i = _skipConstBack(code, _skipSpaceBack(code, dot - 1));
  if (i < 0 || code.codeUnitAt(i) != _equals) return null;
  // An `=` of its own, not `==`, `!=`, `<=`, `+=` and the like.
  if (i > 0 && '=!<>+-*/%&|^?~'.contains(code[i - 1])) return null;
  i = _skipSpaceBack(code, i - 1);
  // The name declared.
  final name = _wordStart(code, i);
  if (name > i) return null;
  i = _skipSpaceBack(code, name - 1);
  // Its type: a name, with type arguments and a `?` after it.
  if (i >= 0 && code.codeUnitAt(i) == _question) {
    i = _skipSpaceBack(code, i - 1);
  }
  if (i >= 0 && code.codeUnitAt(i) == _greater) {
    var depth = 0;
    for (; i >= 0; i--) {
      final c = code.codeUnitAt(i);
      if (c == _greater) depth++;
      if (c == _less && --depth == 0) break;
    }
    if (i < 0) return null;
    i = _skipSpaceBack(code, i - 1);
  }
  final type = _wordStart(code, i);
  if (type > i) return null;
  final word = code.substring(type, i + 1);
  return _notTypes.contains(word) ? null : word;
}

/// Whether the shorthand at [dot] is passed to a call by position, as in
/// `DirectionalFocusIntent(.left)`: what it follows, past a `const`, is the
/// call's parenthesis or a comma between its arguments, and not a name and a
/// colon.
bool _passedByPosition(String code, int dot) {
  final i = _skipConstBack(code, _skipSpaceBack(code, dot - 1));
  if (i < 0) return false;
  final c = code.codeUnitAt(i);
  if (c != _openParen && c != _comma) return false;
  // The innermost bracket open round the dot is a call's parenthesis.
  var depth = 0;
  for (var j = c == _openParen ? i : i - 1; j >= 0; j--) {
    final k = code.codeUnitAt(j);
    if (k == _closeParen || k == _closeBracket || k == _closeBrace) {
      depth++;
    } else if (k == _openParen || k == _openBracket || k == _openBrace) {
      if (depth > 0) {
        depth--;
        continue;
      }
      if (k != _openParen) return false;
      final before = _skipSpaceBack(code, j - 1);
      if (before < 0) return false;
      // A call of a name, or of a type with its arguments.
      if (code.codeUnitAt(before) == _greater) return true;
      final word = _wordStart(code, before);
      return word <= before &&
          !_notCalls.contains(code.substring(word, before + 1));
    }
  }
  return false;
}

/// The index of the parenthesis that closes the one at [open], or the end of
/// [code] when nothing does.
int _closingParen(String code, int open) {
  var depth = 0;
  for (var i = open; i < code.length; i++) {
    if (code[i] == '(') depth++;
    if (code[i] == ')' && --depth == 0) return i;
  }
  return code.length;
}

int _lineOf(String source, int offset) {
  var line = 1;
  for (var i = 0; i < offset; i++) {
    if (source.codeUnitAt(i) == _lf) line++;
  }
  return line;
}

/// A source split into what the rules read: [code] is the source with its
/// comments and the insides of its strings blanked (same length, same line
/// breaks, so an offset in one is an offset in the other, and the quotes
/// stay), and [strings] are the strings in the order they begin.
class _Lexed {
  _Lexed(this.code, this.strings);

  final String code;
  final List<_Str> strings;
}

/// A string literal: where it begins (at its `r`, when raw) and ends, and its
/// text with the escapes decoded and the interpolations taken out.
class _Str {
  _Str(this.start, this.end, this.text);

  final int start;
  final int end;
  final String text;
}

const int _lf = 0x0A;
const int _cr = 0x0D;
const int _tab = 0x09;
const int _space = 0x20;
const int _dot = 0x2E;
const int _bang = 0x21;
const int _question = 0x3F;
const int _greater = 0x3E;
const int _equals = 0x3D;
const int _openParen = 0x28;
const int _closeParen = 0x29;
const int _openBracket = 0x5B;
const int _closeBracket = 0x5D;
const int _comma = 0x2C;
const int _less = 0x3C;
const int _dollar = 0x24;
const int _singleQuote = 0x27;
const int _doubleQuote = 0x22;
const int _slash = 0x2F;
const int _backslash = 0x5C;
const int _openBrace = 0x7B;
const int _closeBrace = 0x7D;
const int _rawPrefix = 0x72; // r

bool _startsIdentifier(int c) =>
    (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F;

bool _continuesIdentifier(int c) =>
    _startsIdentifier(c) || (c >= 0x30 && c <= 0x39);

/// Reads Dart source for comments and strings, which is as much of the
/// language as the rules need.
class _Lexer {
  _Lexer(this.source) : _units = source.codeUnits.toList();

  final String source;
  final List<int> _units;
  final List<_Str> _strings = [];

  _Lexed lex() {
    _code(0, inInterpolation: false);
    _strings.sort((a, b) => a.start.compareTo(b.start));
    return _Lexed(String.fromCharCodes(_units), _strings);
  }

  bool _at(int i, String s) => source.startsWith(s, i);

  void _blank(int from, int to) {
    for (var i = from; i < math.min(to, _units.length); i++) {
      if (_units[i] != _lf && _units[i] != _cr) _units[i] = _space;
    }
  }

  /// Reads code from [i] and returns where it stopped: the end of the source,
  /// or in an interpolation the `}` that closes it.
  int _code(int i, {required bool inInterpolation}) {
    var braces = 0;
    while (i < source.length) {
      final c = source.codeUnitAt(i);
      if (c == _slash && _at(i, '//')) {
        final eol = source.indexOf('\n', i);
        final end = eol < 0 ? source.length : eol;
        _blank(i, end);
        i = end;
      } else if (c == _slash && _at(i, '/*')) {
        // Block comments nest in Dart.
        var depth = 0, end = i;
        do {
          if (_at(end, '/*')) {
            depth++;
            end += 2;
          } else if (_at(end, '*/')) {
            depth--;
            end += 2;
          } else {
            end++;
          }
        } while (end < source.length && depth > 0);
        _blank(i, end);
        i = end;
      } else if (c == _singleQuote || c == _doubleQuote) {
        i = _string(i);
      } else {
        if (inInterpolation && c == _openBrace) braces++;
        if (inInterpolation && c == _closeBrace) {
          if (braces == 0) return i;
          braces--;
        }
        i++;
      }
    }
    return i;
  }

  /// Reads the string whose opening quote is at [i] and returns where it ends.
  int _string(int i) {
    final quote = source.codeUnitAt(i);
    final raw =
        i > 0 &&
        source.codeUnitAt(i - 1) == _rawPrefix &&
        (i == 1 ||
            !(_continuesIdentifier(source.codeUnitAt(i - 2)) ||
                source.codeUnitAt(i - 2) == _dollar));
    final marks = String.fromCharCode(quote) * 3;
    final triple = _at(i, marks);
    final width = triple ? 3 : 1;
    if (raw) _units[i - 1] = _space;
    final text = StringBuffer();
    var j = i + width;
    while (j < source.length) {
      final c = source.codeUnitAt(j);
      if (triple ? _at(j, marks) : c == quote) break;
      // A string with one quote ends at its line: an unterminated one stops
      // here rather than eating the file.
      if (!triple && (c == _lf || c == _cr)) break;
      if (!raw && c == _backslash) {
        j = _escape(j, text);
        continue;
      }
      if (!raw && c == _dollar && j + 1 < source.length) {
        final next = source.codeUnitAt(j + 1);
        if (next == _openBrace) {
          _blank(j, j + 2);
          j = _code(j + 2, inInterpolation: true);
          _blank(j, j + 1);
          j++;
          continue;
        }
        if (_startsIdentifier(next)) {
          var end = j + 2;
          while (end < source.length &&
              _continuesIdentifier(source.codeUnitAt(end))) {
            end++;
          }
          _blank(j, end);
          j = end;
          continue;
        }
      }
      text.writeCharCode(c);
      _blank(j, j + 1);
      j++;
    }
    final closed = j < source.length;
    final end = closed ? j + width : j;
    _strings.add(_Str(raw ? i - 1 : i, end, text.toString()));
    return end;
  }

  /// Decodes the escape that starts at the backslash at [j] into [text], and
  /// returns where it ends.
  int _escape(int j, StringBuffer text) {
    final n = source.length;
    if (j + 1 >= n) return n;
    var end = j + 2;
    switch (source[j + 1]) {
      case 'n' || 'r' || 't' || 'f' || 'b' || 'v':
        text.write(' ');
      case 'x':
        end = math.min(j + 4, n);
        text.write('�');
      case 'u':
        if (_at(j + 2, '{')) {
          final close = source.indexOf('}', j + 2);
          end = close < 0 ? n : close + 1;
        } else {
          end = math.min(j + 6, n);
        }
        text.write('�');
      default:
        text.write(source[j + 1]);
    }
    _blank(j, end);
    return end;
  }
}
