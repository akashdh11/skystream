import 'dart:io';

import 'package:meta/meta.dart';

import 'public_host.dart' show publicHostOf;
import 'redaction.dart';

/// What the log, a crash record and a report may say of [text] (plan 6F,
/// ruling R1): nothing that could sign somebody in, and not who the person is.
///
/// - An address is cut to its host, the number of its parts and a known ending
///   ([redactAddresses]). A key can stand in the path, where no pattern knows
///   it. One written encoded (`https%3A%2F%2F…`, as in a magnet's trackers or
///   behind a redirect) counts as one. A host that an error names alone loses
///   what looks like a key ([publicHostOf]).
/// - A credential's value goes ([redactSecrets]), and here the short names too,
///   which stand in too many innocent places for every caller of that: `key=`,
///   `sig=`, `auth=`, `pass=`, `pwd=`, `sid=`, `session=`, and `code=` behind `?`
///   or `&`, since elsewhere it is an error's number. So does a whole value in
///   quotes, and a list or a map behind such a name.
/// - The code that signs a device in, the hash that names a torrent and the keys
///   that unlock a film are written `…` ([_withoutCodesAndKeys]).
/// - The folder of a person's own is written `~`, because it is called after
///   them, and a mail address goes.
///
/// Titles, sites and other folders stay, and the page that shows the log says
/// so.
///
/// It costs each line a few linear scans, and a line without any of it no more.
/// Two calls give what one does: a line is cleaned on its way into the log and
/// again when it is read back. [home] is this computer's own folder, for a test.
String cleanForLog(String text, {String? home}) {
  if (text.isEmpty) return text;
  final (marked, mark) = withMarks(text);
  var clean = redactAddresses(
    _cutEncodedAddresses(_withoutCharacterCodes(marked)),
    describe: true,
  );
  clean = clean.replaceAllMapped(
    _namedHost,
    (match) => '${match[1]}${publicHostOf(match[2]!)}',
  );
  clean = _withoutHome(clean, home ?? _home);
  clean = _withoutMail(clean, mark);
  clean = _withoutCodesAndKeys(clean);
  // A list or a map before a value: one can stand in the other.
  clean = _withoutGroups(clean, mark);
  clean = _withoutQuoted(clean, mark);
  if (_pairWord.hasMatch(clean)) {
    clean = clean.replaceAllMapped(
      _quotedValue,
      (match) => '${match[1]}${match[2]}$mark${match[2]}',
    );
  }
  // It writes placeholders, and a name may stand behind one: marks again.
  clean = redactSecrets(clean).replaceAll(kRedactedPlaceholder, mark);
  return _withoutPairs(clean, mark).replaceAll(mark, kRedactedPlaceholder);
}

/// [cleanForLog] for a stack, or a trace of the system's.
///
/// A line that names a place in the code loses its address and the person's
/// folder only: `token_service.dart:12` looks like a credential to the
/// patterns, and the number is what a reader needs. Any other line is a message,
/// which a Java trace quotes, and is cleaned as one.
String cleanStackForLog(String stack, {String? home}) => stack
    .split('\n')
    .map(
      (line) => _frame.hasMatch(line)
          ? _withoutHome(redactAddresses(line, describe: true), home ?? _home)
          : cleanForLog(line, home: home),
    )
    .join('\n');

/// A place in the code: Dart's `#1  f (package:a/b.dart:1:2)`, the short form
/// `package:a/b.dart 1:2  f`, and Java's and JavaScript's `at f(C.kt:12)`.
///
/// Behind `at` stands a name with its place in brackets, or the place alone: a
/// message can begin with that word too.
final RegExp _frame = RegExp(
  r'^\s*(?:#\d+\s|(?:package|dart):\S+\s'
  r'|at\s+(?:[^\s(=]+(?:\s[^\s(=]+){0,3}\s?\([^()=]*(?:[()]|$)|[^\s=]+:\d+\s*$))',
);

/// The patterns, by name, for the tests that time each on its worst input.
@visibleForTesting
Map<String, RegExp> get debugLogPatterns => {
  'character code': _characterCode,
  'encoded address': _encodedAddress,
  'named host': _namedHost,
  'home': _homes,
  'short name': _shortName,
  'quoted short name': _quotedShortName,
  'code': _code,
  'encoded pair': _encodedPair,
  'authorization': _authorization,
  'mapped short name': _mappedShortName,
  'quoted value': _quotedValue,
  'camel key': _camelKey,
  'header name': _headerName,
  'group': _group,
  'quoted': _quoted,
  'quoted pair': _quotedPair,
  'pair word': _pairWord,
  'named code': _namedCode,
  'torrent hash': _torrentHash,
  'named hash': _namedHash,
  'key pair': _keyPair,
  'web key part': _webKeyPart,
  'code word': _codeWord,
};

/// A character of an address or of a pair, by its number: `\u002F` as JSON inside
/// a page has it, `\x2F` as its script has it, `&#x2F;` as HTML has it.
final RegExp _characterCode = RegExp(
  r'(\\{0,14})\\(?:u00|x)(2[236F]|3[ADF]|40)|&#(?:x(2[3F]|3[ADF]|40)|(35|47|58|61|63|64));',
  caseSensitive: false,
);

/// [text] with those written plainly, so that the patterns can read them. A quote
/// keeps the escapes before it: it stands in a text inside a text.
String _withoutCharacterCodes(String text) {
  if (!text.contains(r'\u00') &&
      !text.contains(r'\x') &&
      !text.contains('&#')) {
    return text;
  }
  return text.replaceAllMapped(_characterCode, (match) {
    final decimal = match[4];
    final number = decimal != null
        ? int.parse(decimal)
        : int.parse(match[2] ?? match[3]!, radix: 16);
    final escapes = number == 0x22 ? '${match[1]}\\' : '';
    return '$escapes${String.fromCharCode(number)}';
  });
}

/// The characters `%25`, by which a text that is encoded again writes its `%`,
/// up to three times over.
const String _percent = '%(?:25){0,3}';

/// An encoded address: its scheme and all that can belong to it. A scheme starts
/// where a word does, or right after another encoded character.
final RegExp _encodedAddress = RegExp(
  '(?<=$_percent[0-9a-f]{2}|(?<![a-z0-9+.\\-]))'
  '([a-z][a-z0-9+.\\-]{0,20})'
  '${_percent}3A${_percent}2F${_percent}2F'
  '''([^\\s"'<>&]*)''',
  caseSensitive: false,
);

/// The encoded characters that part an address.
final RegExp _encodedPart = RegExp(
  '$_percent(2F|3F|23|3A|40)',
  caseSensitive: false,
);

/// [text] with its encoded addresses written plainly and cut. They are cut
/// here, where it is still plain how far each goes.
String _cutEncodedAddresses(String text) {
  if (!text.contains('%')) return text;
  return text.replaceAllMapped(_encodedAddress, (match) {
    final rest = match[2]!.replaceAllMapped(
      _encodedPart,
      (part) => String.fromCharCode(int.parse(part[1]!, radix: 16)),
    );
    return redactAddresses('${match[1]}://$rest', describe: true);
  });
}

/// A host that an error of Dart's, Java's or a player's names without its
/// address: `Failed host lookup: 'a.example'`, `address = a.example, port = 443`,
/// `host: a.example, port: 443`, `Unable to resolve host "a.example"`.
final RegExp _namedHost = RegExp(
  r'''((?:host lookup:|host(?:name)?["']?:?|address =|UnknownHostException:'''
  r'''|connect(?:ing)? to) ["'/]?)'''
  r'([\w\-]+(?:\.[\w\-]+)+)',
  caseSensitive: false,
);

/// A folder of somebody's own, on Windows, macOS and Linux, with the letter of
/// its drive. The last part is the person's name, which on Windows may hold
/// spaces: it counts whole where the path goes on. `/home/…` counts only where
/// it goes on: the app has a page of that name.
final RegExp _homes = RegExp(
  r'(?:(?<![A-Za-z])[A-Za-z]:)?'
  r'(?:(?:\\{1,4}|/)[Uu]sers(?:\\{1,4}|/)'
  r'''(?:[^\\/:*?"<>|\r\n]{1,64}(?=\\)|[^\\/:*?"<>|\s]{1,64}(?=/)|[^\\/:*?"'<>|\s]{1,64})'''
  r'''|/home/[^/\s:"'<>]{1,64}(?=/)'''
  // Where Linux puts a stick or a drive: under the person's name too.
  r'''|(?<![\w.\-~])/(?:run/)?media/[^/\s:"'<>]{1,64}(?=/))''',
);

/// The person's folder on this computer. On Windows `HOME` is another program's.
final String? _home = Platform.isWindows
    ? Platform.environment['USERPROFILE']
    : Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];

/// [_ownFolder] of the folder it was asked for last: there is one in a run.
(String, RegExp)? _own;

/// The folder [home] in every spelling of it: with either slash, twice escaped,
/// its spaces as `%20`, and on Windows in big or small letters. Only this finds
/// a name of two words that nothing follows, as in `C:\Users\Ann Example'`.
RegExp _ownFolder(String home) {
  if (_own case (final of, final pattern) when of == home) return pattern;
  final pattern = RegExp(
    home
            .split(RegExp(r'[\\/]'))
            .map((part) => part.split(' ').map(RegExp.escape).join('(?: |%20)'))
            .join(r'(?:\\{1,4}|/)') +
        r'(?![A-Za-z0-9_.\-])',
    caseSensitive: !home.contains(r'\'),
  );
  _own = (home, pattern);
  return pattern;
}

String _withoutHome(String text, String? home) {
  var clean = text;
  // A folder at the top, as `/` or `/data` on a phone, is nobody's.
  if (home != null && home.lastIndexOf(RegExp(r'[\\/]')) > 0) {
    clean = clean.replaceAll(_ownFolder(home), '~');
  }
  return clean.replaceAll(_homes, '~');
}

/// [text] with [mark] in place of each mail address, its `@` written plainly or
/// encoded.
///
/// It looks at each `@` in turn, back over what can be a name and forward over
/// what can be a host, never past the one before, so it stays linear.
String _withoutMail(String text, String mark) {
  StringBuffer? out;
  var copied = 0;
  var before = 0;
  for (final at in _at.allMatches(text)) {
    var start = at.start;
    while (start > before && _isMailName(text.codeUnitAt(start - 1))) {
      start--;
    }
    var end = at.end;
    while (end < text.length && _isHost(text.codeUnitAt(end))) {
      end++;
    }
    before = at.end;
    final host = text.substring(at.end, end);
    final top = _topLevel.firstMatch(host);
    if (start == at.start || top == null) continue;
    (out ??= StringBuffer())
      ..write(text.substring(copied, start))
      ..write(mark);
    copied = at.end + top.end;
  }
  if (out == null) return text;
  return (out..write(text.substring(copied))).toString();
}

final RegExp _at = RegExp('@|${_percent}40');

/// A host up to its last name, which is two letters or more: `3.50.3` is a
/// version, and `_HomeState@18311458.build` one of Dart's private names.
final RegExp _topLevel = RegExp(r'^(?!\d{6,}\.).*[^.\-]\.[^\d.\-_][^\d.\-_]+');

/// Whether [unit] can stand in a mail address before its `@`. Letters outside
/// ASCII can.
bool _isMailName(int unit) => _isHost(unit) || unit == 0x25 || unit == 0x2B;

/// Whether [unit] can stand in a host: a letter, a digit, `.`, `-` or `_`.
bool _isHost(int unit) =>
    (unit >= 0x30 && unit <= 0x39) ||
    (unit >= 0x41 && unit <= 0x5A) ||
    (unit >= 0x61 && unit <= 0x7A) ||
    unit == 0x2D ||
    unit == 0x2E ||
    unit == 0x5F ||
    (unit > 0xBF && unit < 0x2000);

/// The short names, each a word of its own: `monkey=1` stays. One may start
/// right after an encoded character. The session of a site is known by the names
/// PHP, Java and ASP give it too.
const String _short =
    '(?:(?<![A-Za-z0-9])|(?<=$_percent[0-9A-Fa-f]{2}))'
    '(?:(?:access|auth|pass|secret)?key|passphrase|sig|auth|pass|pwd|sid'
    '|(?:php|j)?sess(?:ion)?(?:[_-]?id)?|aspsessionid[a-z]{8})';

/// What a value can't hold, and what is none, as for [redactSecrets].
const String _value =
    r'''(?![{\[]\s*[}\]](?![^\s"'\\&,;}\)\]]))[^\s"'&,;}\)\]]+''';

/// `key=value`, but not `key == value` or `key != null` out of a failed
/// assertion.
final RegExp _shortName = RegExp(
  '($_short[ \\t]*=(?!=)[ \\t]*["\']?)$_value',
  caseSensitive: false,
);

/// `"key":"value"`, with quotes round the name, as JSON has them. Without them
/// it is a sentence.
final RegExp _quotedShortName = RegExp(
  '((["\'])$_short\\2[ \\t]*:[ \\t]*["\']?)$_value',
  caseSensitive: false,
);

/// `{pass: value, …}` and `{pass: 'value'}`, as Dart and JavaScript print a map.
/// `key` and `session` are left out: they name too much that is no secret. A
/// passphrase or a passkey is one outside a map too.
final RegExp _mappedShortName = RegExp(
  '((?:(?<=[{,][ \\t]{0,2})'
  '(?:(?:access|auth|pass|secret)key|passphrase|pass|pwd|sig|sid|auth)'
  '|(?<![A-Za-z0-9])(?:passphrase|passkey))'
  '[ \\t]*:[ \\t]*)(?:$_quote${_inside(2)}(?:\\2)?|$_value)',
  caseSensitive: false,
);

/// A name in one word that ends in `Key`, as our own bridge and many sites write
/// theirs: `tmdbKey`, `debridKey`, `TMDBKey`. The capital tells it from `monkey`.
/// What [_withoutCodesAndKeys] has written stays.
final RegExp _camelKey = RegExp(
  '((?:(?<![A-Za-z0-9])[A-Za-z0-9]{1,31}Key'
  '(?:\\\\{0,15}["\'][ \\t]*:|[ \\t]*=(?!=))'
  // Without quotes it is a word of a sentence, but for one in a map, and one
  // before what looks like a key: eight characters or more, a digit among them.
  '|(?<=[{(\\[,][ \\t]{0,2})[A-Za-z0-9]{1,31}Key[ \\t]*:'
  '|(?<![A-Za-z0-9])[A-Za-z0-9]{1,31}Key[ \\t]*:'
  '(?=[ \\t]*[A-Za-z0-9_\\-]{8})(?=[ \\t]*[A-Za-z_\\-]{0,60}[0-9]))[ \\t]*)'
  '(?!$_anyQuote?…)(?:$_quote${_inside(2)}(?:\\2)?|$_value)',
);

/// A header of a service's own: `X-Auth: value`, `X-Key: value`,
/// `X-Session-Id: value`.
final RegExp _headerName = RegExp(
  '((?<![A-Za-z0-9_\\-])X-(?:[A-Za-z0-9]{1,20}-){0,3}'
  '(?:auth|key|pass|sid|session(?:-?id)?)[ \\t]*[:=][ \\t]*)$_value',
  caseSensitive: false,
);

/// `password="a value, in quotes"`, whose name has none. The patterns of
/// [redactSecrets] read a value up to the first space or comma.
final RegExp _quotedValue = RegExp(
  '((?:(?:$credentialNames)[A-Za-z0-9_.\\-]{0,40}[ \\t]*[:=]'
  '|$_short[ \\t]*=)(?!=)[ \\t]*)$_quote${_inside(2)}(?:\\2)?',
  caseSensitive: false,
);

/// The name of a credential, or of several, and the bracket that opens what
/// stands behind it: `"tokens":{"a":"value"}`, `tokenInfo: [value, value]`; and
/// the name of a list of torrents' hashes.
final RegExp _group = RegExp(
  '((?:$_quotedName|(?:(?:$credentialNames)[A-Za-z0-9_.\\-]{0,40}'
  '|(?<![A-Za-z0-9])(?:info_?|torrent_?)?hashes)$_anyQuote?)'
  '\\s*[:=]\\s*)([{\\[])',
  caseSensitive: false,
);

/// [text] with [mark] in place of each list or map behind a credential's name, to
/// the bracket that closes it. A bracket in quotes closes nothing, and neither
/// does one of the other kind. Where the text was cut off in it, all the rest
/// goes.
String _withoutGroups(String text, String mark) {
  if (!text.contains('{') && !text.contains('[')) return text;
  StringBuffer? out;
  var copied = 0;
  for (final match in _group.allMatches(text)) {
    if (match.start < copied) continue;
    final end = _endOfGroup(text, match.end - 1);
    // Nothing in it is nothing to hide.
    if (text.substring(match.end, end).trim().length < 2) continue;
    // A list that begins with a text is written as one.
    final first = _firstQuote.matchAsPrefix(text, match.end);
    final quote = match[3] == '[' && first != null ? first[1]! : '';
    (out ??= StringBuffer())
      ..write(text.substring(copied, match.end - 1))
      ..write('$quote$mark$quote');
    copied = end;
  }
  if (out == null) return text;
  return (out..write(text.substring(copied))).toString();
}

/// The quote right at the start of a list, with the escapes before it.
final RegExp _firstQuote = RegExp(r'''[\s,]*(\\{0,15}["'])''');

/// Where the list or map ends whose bracket stands at [open]: behind the one that
/// closes it, or at the end of [text].
int _endOfGroup(String text, int open) {
  // The brackets that close those that are open, the innermost last.
  final closing = <int>[];
  // The quote of the text we are in and how many escapes it has, or null.
  int? quote;
  var quoteEscapes = 0;
  var escapes = 0;
  for (var i = open; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (unit == 0x5C) {
      escapes++;
      continue;
    }
    if (unit == 0x22 || unit == 0x27) {
      if (quote == null) {
        quote = unit;
        quoteEscapes = escapes;
      } else if (unit == quote &&
          escapes >= quoteEscapes &&
          // A backslash at the end of the text before it is written as twice as
          // many as a quote's own and one more. Any other number of them is a
          // quote further in.
          (escapes - quoteEscapes) % (2 * (quoteEscapes + 1)) == 0) {
        quote = null;
      }
    } else if (quote == null) {
      if (unit == 0x7B) {
        closing.add(0x7D);
      } else if (unit == 0x5B) {
        closing.add(0x5D);
      } else if (unit == closing.last) {
        closing.removeLast();
        if (closing.isEmpty) return i + 1;
      }
    }
    escapes = 0;
  }
  return text.length;
}

/// A quoted name of a credential, from its first quote to its last. Text inside
/// a text has its quotes escaped, once for each time it was put into another.
const String _quotedName =
    r'''(["'])(?:'''
    r'[\w.\-]{0,40}(?:tokens?|secrets?|passwords?|passwd|passphrase|credentials?'
    r'|authorization|signature|cookies?2?|session[_-]?id'
    r'|(?:api|app|access|auth|client|license|pass|private|secret|user)[_-]?key)'
    r'|(?:[\w.\-]{0,40}[_.\-])?(?:key|pass|pwd|auth|sig|sid|session)'
    r')\\{0,15}\2';

/// An opening quote, with the escapes before it.
const String _quote = r'''(\\{0,15}["'])''';

/// What stands between the quote of [group] and the next one like it. A quote
/// with more escapes belongs to a text further in.
String _inside(int group) =>
    '(?:(?!\\$group)(?:\\\\+[^\\\\\\r\\n]|[^\\\\\\r\\n]))*';

/// `"name":"value"`, whose quotes may be escaped, as in a body that was put into
/// another body.
final RegExp _quoted = RegExp(
  '($_quotedName\\s*:\\s*)$_quote${_inside(3)}(?:\\3)?',
  caseSensitive: false,
);

/// `["name","value"]` and `{"name":"name","value":"value"}`, as lists of headers
/// have them. What has a `:` behind it is the next field's name.
final RegExp _quotedPair = RegExp(
  '($_quotedName\\s*,\\s*'
  r'''(?:\\{0,15}["'](?:value|val|v)\\{0,15}["']\s*:\s*)?)'''
  '$_quote${_inside(3)}(?:\\3(?!\\s*:)|(?=[\\r\\n]|\$))',
  caseSensitive: false,
);

/// [text] without the value behind a quoted name, however deep in another text
/// it stands. The patterns of [redactSecrets] know one quote, right behind the
/// name.
String _withoutQuoted(String text, String mark) {
  String keepName(Match match) => '${match[1]}${match[3]}$mark${match[3]}';
  return text
      .replaceAllMapped(_quoted, keepName)
      .replaceAllMapped(_quotedPair, keepName);
}

/// The code a service sends back with a person who signed in: in a query, or
/// first in a form that goes on.
final RegExp _code = RegExp(
  '((?:[?&]|&amp;|$_percent(?:3F|26))code(?:=|${_percent}3D)'
  '|(?<![A-Za-z0-9_.\\-])code=(?=[^\\s&]{8,200}&))$_value',
  caseSensitive: false,
);

/// A quote, as HTML and as an address writes it.
const String _encodedQuote = '(?:&quot;|&#(?:34|39|x22|x27);|${_percent}2[27])';

/// Any name with its value, short or long, where the quotes or the separator
/// are encoded. The value runs on through what is encoded, to the first
/// character that can't be part of one.
final RegExp _encodedPair = RegExp(
  '((?:$credentialNames|$_short)[A-Za-z0-9_.\\-]{0,40}'
  '(?:$_encodedQuote[ \\t]*(?:[:=]|${_percent}3[AD])|${_percent}3[AD])'
  '(?:[ \\t]*$_encodedQuote)?)$_value',
  caseSensitive: false,
);

/// The whole value of an `Authorization` header: [redactSecrets] takes its
/// first word, and `Digest` has its fields behind that, each with a `=`. In a
/// map on one line the next name, with its `:`, ends it.
final RegExp _authorization = RegExp(
  r'''(authorization["']?[ \t]*[:=][ \t]*)(?:(["'])(?:\\.|(?!\2)[^\\\r\n])*\2|\S(?:(?!,[ \t]*[\w.\-]{1,40}["']?:)[^\r\n])*)''',
  caseSensitive: false,
);

/// What one of the pairs above has to hold: most lines hold none of it.
final RegExp _pairWord = RegExp(
  'key|sig|auth|pass|pwd|sid|sess|token|secret|sign|'
  '(?:[?&;]|$_percent(?:3F|26))code|code=',
  caseSensitive: false,
);

String _withoutPairs(String text, String mark) {
  if (!_pairWord.hasMatch(text)) return text;
  String keepName(Match match) => '${match[1]}$mark';
  String keepQuotes(Match match) =>
      '${match[1]}${match[2] ?? ''}$mark${match[2] ?? ''}';
  return text
      .replaceAllMapped(_authorization, keepQuotes)
      .replaceAllMapped(_encodedPair, keepName)
      .replaceAllMapped(_camelKey, keepQuotes)
      .replaceAllMapped(_headerName, keepName)
      .replaceAllMapped(_shortName, keepName)
      .replaceAllMapped(_quotedShortName, keepName)
      .replaceAllMapped(_mappedShortName, keepQuotes)
      .replaceAllMapped(_code, keepName);
}

/// A quote, plain, encoded, or escaped once for each text it was put into.
const String _anyQuote =
    '(?:(?:\\\\|${_percent}5C){0,15}(?:["\']|$_encodedQuote))';

/// What stands between a name and its value, plain or encoded. `==` is a
/// comparison.
const String _anySign = '[ \\t]*(?:[:=](?!=)|${_percent}3[AD])[ \\t]*';

/// A value behind [_anySign]: all between two quotes, or up to what can't be
/// part of one. Its one group is the opening quote.
const String _anyValue =
    '(?:($_anyQuote)(?:(?!$_anyQuote)[^\\r\\n])*'
    '|(?:(?!$_anyQuote)[^\\s"\'&,;(){}\\[\\]])+)';

/// The names that need nothing beside them to tell a secret: the codes by which
/// a device signs in (RFC 8628), a torrent's hash, and the key of an extension's
/// link. A bare `code` is an error's number.
final RegExp _namedCode = RegExp(
  '((?:(?:user|device)[_-]?code|code[_-]?verifier|info[_-]?hash|drm[_-]?key)'
  '$_anyQuote?$_anySign)$_anyValue',
  caseSensitive: false,
);

/// `urn:btih:` and `urn:btmh:` with the hash of a torrent. All of the run goes,
/// however long it is, since the text may have been cut off in it. `dht:` has
/// one behind it in a Stremio stream. A hash alone can be a commit.
final RegExp _torrentHash = RegExp(
  '((?:bt[im]h|dht(?=(?::|${_percent}3A)[0-9a-f]{40}))(?::|${_percent}3A))'
  '[a-z0-9]+',
  caseSensitive: false,
);

/// A torrent's hash behind the name that sites, debrid services and TorrServer
/// give it, in one of its two spellings and nothing else: a file's SHA-256 stays.
final RegExp _namedHash = RegExp(
  '((?<![A-Za-z0-9])(?:(?:info_?|torrent_?)?hash|link)$_anyQuote?$_anySign$_anyQuote?)'
  '(?:[0-9a-f]{40}|[a-z2-7]{32})(?![0-9a-z])',
  caseSensitive: false,
);

/// A ClearKey's id and its key, 32 digits each: `id:key`, `id=key`, and
/// `"id":"key"` in a map. The id may be written as a UUID, and of a key that was
/// cut off goes what is left, but for a few digits. 32 digits alone can be an MD5.
///
/// It looks for some digits first, which keeps it cheap on a line without them.
final RegExp _keyPair = RegExp(
  '(?=[0-9a-f]{8})(?:(?<![0-9a-f])|(?<=$_percent[0-9a-f]{2}))'
  '[0-9a-f]{8}(?:-?[0-9a-f]{4}){3}-?[0-9a-f]{12}'
  '($_anyQuote?$_anySign$_anyQuote?)'
  '(?:[0-9a-f]{32}(?![0-9a-f])|[0-9a-f]{8,31}(?![0-9a-f\\-]))',
  caseSensitive: false,
);

/// What [_withoutWebKeys] reads: a brace that opens an object (group 1) or
/// closes one (group 2), or a field of a JSON Web Key with its value. Its name
/// is group 4, or 5 where it has no quotes, as Dart prints a map.
final RegExp _webKeyPart = RegExp(
  '(\\{|${_percent}7B)|(\\}|${_percent}7D)|'
  '((?:$_anyQuote(k(?:id|ty|ey)?)$_anyQuote'
  '|(?<=[{,][ \\t]{0,2})(k(?:id|ty|ey)?))$_anySign)$_anyValue',
  caseSensitive: false,
);

/// What the others of these have to hold: most lines hold none of it.
final RegExp _codeWord = RegExp(
  '(?:user|device)[_-]?code|code[_-]?verifier|hash|link|drm[_-]?key|bt[im]h|dht'
  '|k(?:id|ty)',
  caseSensitive: false,
);

/// [text] without the codes, hashes and keys that no pattern of
/// [redactSecrets] knows.
///
/// They are written `…`, as what is cut of an address is, and not
/// [kRedactedPlaceholder]: that can stand for a credential's name to
/// [redactSecrets], so a second call would take the words behind it too.
String _withoutCodesAndKeys(String text) {
  final clean = text.replaceAllMapped(_keyPair, (match) => '…${match[1]}…');
  if (!_codeWord.hasMatch(clean)) return clean;
  return _withoutWebKeys(
    clean
        .replaceAllMapped(
          _namedCode,
          (match) => '${match[1]}${match[2] ?? ''}…',
        )
        .replaceAllMapped(_torrentHash, (match) => '${match[1]}…')
        .replaceAllMapped(_namedHash, (match) => '${match[1]}…'),
  );
}

/// [text] without the keys, and their ids, in its JSON Web Keys:
/// `{"kty":"oct","kid":"…","k":"…"}`, in any order.
///
/// A `k` says nothing by itself, so it goes only out of an object that has a
/// `kid` or a `kty` too. `key` counts as one, as the CloudStream engine names it.
String _withoutWebKeys(String text) {
  // The fields of each object that is open, the innermost last. The first is
  // the one whose start is cut off, or the text around them all, where a name
  // without quotes is a word.
  final open = [<RegExpMatch>[]];
  final secret = <int>{};
  String nameOf(RegExpMatch field) => (field[4] ?? field[5])!.toLowerCase();
  void close() {
    final fields = open.removeLast();
    final names = fields.map(nameOf).toSet();
    if (!names.contains('k') && !names.contains('key')) return;
    if (!names.contains('kid') && !names.contains('kty')) return;
    secret.addAll([
      for (final field in fields)
        if (nameOf(field) != 'kty') field.start,
    ]);
  }

  for (final part in _webKeyPart.allMatches(text)) {
    if (part[1] != null) {
      open.add([]);
    } else if (part[2] != null) {
      close();
      if (open.isEmpty) open.add([]);
    } else if (part[4] != null || open.length > 1) {
      open.last.add(part);
    }
  }
  while (open.isNotEmpty) {
    close();
  }
  if (secret.isEmpty) return text;
  return text.replaceAllMapped(
    _webKeyPart,
    (part) =>
        secret.contains(part.start) ? '${part[3]}${part[6] ?? ''}…' : part[0]!,
  );
}
