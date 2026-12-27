import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'public_host.dart';

/// Marker substituted for anything that looks like a credential.
const String kRedactedPlaceholder = '<redacted>';

/// [kRedactedPlaceholder] as a pattern reads it: as one piece of a match
/// (Ruling 2E-70). A caller's own scrub runs before the patterns
/// ([redactAndCut]'s `scrub`, Ruling 2E-69), so a secret it took out sits
/// inside what a pattern reads; a class that stops at `<` or `>` would end
/// the match there and leave the rest of an address, a token or a value in
/// the clear. Every class below that stops at `<` or `>` reads it through
/// [_heldRunOf] or [_heldRun]; the others already read it. And it stands
/// where a credential's name or a scheme word would be (Ruling 2E-75): a
/// secret the scrub took out can be the name, or a word of it, so the value
/// after it still goes, and so may a word after a placeholder that needn't
/// have, the safe direction.
///
/// On a text that holds no placeholder, every pattern gives the answers it
/// gave before it read one. On a text that already holds one, the patterns
/// take out more in the shapes they read it in, but not always. An address
/// or a token that reads through a placeholder can swallow a credential's
/// name glued to it with no space, whose value is then left, and a second
/// redaction can take out more than the first (re-check 6, accepted). A
/// placeholder stands for a whole cookie's name too, and then the rest of
/// its line goes as a cookie's value does (Ruling 2E-85), the safe
/// direction. And after a placeholder that stands for the scheme word, a run
/// that holds a credential's word and has a separator right after it is a
/// name to [_bearerToken], not a token: so a token that itself holds such a
/// word, with a separator after it, stays (re-check 7, accepted).
final String _held = RegExp.escape(kRedactedPlaceholder);

/// A run of [characters], a class, and placeholders, maybe empty: the runs
/// of [characters] between placeholders, each read by one loop of the class,
/// so no character can be read two ways and a match that fails gives the
/// run back once.
String _heldRunOf(String characters) => '$characters*(?:$_held$characters*)*';

/// A run of [characters] and placeholders that starts with [least] of
/// [characters] or holds a placeholder: the placeholder stands for a secret
/// of 4 or more characters, which made the run long enough. The lookahead
/// decides which before the run is read.
String _heldRun(String characters, int least) =>
    '(?=$characters*$_held|$characters{$least})${_heldRunOf(characters)}';

/// The words a credential has to carry for any pattern below to match it.
///
/// Every name [_secretAssignment] looks for holds `key`, `token`, `secret`,
/// `auth`, `pass` or `sign`, or is `session_id`, TMDB's name for a sign-in, which
/// travels in its addresses (batch 2, part B); [_bearerToken] needs `bearer`, `basic` or `token`;
/// a JWT, which [_redactJsonWebTokens] finds, starts with `eyJ`; every field
/// [_cookieField] finds has a name ending in `cookie` or `cookies`; and every
/// match of [_cloudflareCookie] and the two record patterns names one of
/// Cloudflare's cookies, which holds `cf_` (`cf_clearance`, `__cf_bm`,
/// `cf_chl_…`), `cflb` (`__cflb`) or `cfuvid` (`_cfuvid`). `clearance` stays
/// from Ruling 2F-48.
///
/// One linear scan for these words costs far less than the regex passes an
/// entry would otherwise run (audit perf-04 F10), and most entries hold none
/// of them. The scan may send an innocent line on to the patterns (`design`,
/// `keyboard`) but never keeps a credential from them, so skipping the patterns
/// when it finds nothing changes no output.
///
/// Keep it that way: a new pattern, or a new name in [_secretAssignment], must
/// hold one of these words, or its own word goes into this list, and the corpus
/// in `redaction_test.dart` needs a line with the new credential. A
/// placeholder passes too: it can stand for any of these words (Ruling
/// 2E-75).
///
/// The `{0,40}` bound after [_secretAssignment]'s keyword stays necessary: a
/// long line with a keyword somewhere still reaches that pattern, and
/// `redaction_test.dart` times lines of 100,000 characters. The cookie
/// patterns start where a name starts and bound what comes before their word
/// (Ruling 2F-56), or start with the word itself, so nothing in front of it
/// can backtrack.
final RegExp _credentialWord = RegExp(
  r'key|token|secret|auth|pass|sign|bearer|basic|eyj|cookie|clearance|cf_|cflb|cfuvid|'
  'session_id|$_held',
  caseSensitive: false,
);

/// A header or field whose name ends in `cookie` or `cookies`, in a header
/// dump, a JSON body, a map's `toString()` or a query (Rulings 2F-48 and
/// 2F-56): `Cookie`, `Set-Cookie`, `cookies`, and a compound of words joined
/// by `-`, `_` or a capital (`X-Cookie`, `Set-Cookie2`, `request_cookies`,
/// `requestCookies`), at most four joined words and a camel prefix of 40
/// characters before the word. Its whole value goes: a cookie header holds
/// several pairs, so the value runs to its closing quote when it is quoted
/// (escaped quotes inside it kept), else to the line's end, the rest of a
/// map's `toString()` with it. A quoted value with no closing quote on its
/// line runs to the line's end.
///
/// Group 3 is the opening quote of a quoted value. The name may not run on
/// from another word without a join (`mycookie`, `fortunecookie`) or into one
/// (`X-Cookie-Id`, `cookie_consent`, `cookiesEnabled`). Case is spelled out
/// in the word, so a camel prefix sees its capital. A placeholder is a word
/// of the name, joined or before the capital (Ruling 2E-75), and it may be
/// the name's last word in place of the cookie word (Ruling 2E-85), with
/// the cookie word's `s` or `2` after it (Ruling 2E-88): a settings text can
/// be a whole cookie's name (`session_cookie`, `cf_clearance`) or its cookie
/// word, which leaves `<redacted>s` of `cookies` and `Set-<redacted>2` of
/// `Set-Cookie2`. So after a placeholder and a separator the rest of the
/// line goes, or a quoted value, to its closing quote, as a real cookie
/// name's does, the safe direction. A name may start right after a
/// placeholder.
final RegExp _cookieField = RegExp(
  '(?<![A-Za-z0-9_\\-])'
  '((?:(?:$_held|[A-Za-z0-9]{1,40})[-_]){0,4}'
  '(?:(?:[A-Za-z0-9]{0,39}[a-z0-9](?=C)|$_held(?=C))?'
  '[Cc][Oo][Oo][Kk][Ii][Ee][Ss]?2?|$_held[Ss]?2?))'
  r'''(["']?[ \t]*[:=][ \t]*)(?:(["'])(?:\\.|(?!\3)[^\\\r\n])*\3|\S[^\r\n]*)''',
);

/// Cloudflare's cookie names: the clearance, bot management, a challenge's
/// own, load balancing, and the visitor id (Ruling 2F-56).
const String _cloudflareNames =
    r'(?:cf_clearance|__cf_bm|cf_chl_[A-Za-z0-9_]*|__cflb|_cfuvid)';

/// One of Cloudflare's cookies, named anywhere with its value, in any of the
/// shapes above (Rulings 2F-48 and 2F-56). The value stops where a cookie's
/// does. A placeholder is such a name too (Ruling 2E-85): a settings text
/// can be one, glued to a word where [_cookieField] reads no name.
final RegExp _cloudflareCookie = RegExp(
  '($_cloudflareNames|$_held)'
  r'''(["']?[ \t]*[:=][ \t]*)(["']?)([^\s"';,&)}\]]+)''',
  caseSensitive: false,
);

/// The end of a record's value: quoted, to its closing quote (group 2), or
/// bare, to where a value stops.
const String _recordValue =
    r'''(?:(["'])(?:\\.|(?!\2)[^\\\r\n])*\2|[^\s"',;})\]]+)''';

/// A cookie written as a record whose name is one of Cloudflare's, name
/// first: JSON's `{"name":"cf_clearance","value":"…"}`, StoredCookie's
/// `{n: cf_clearance, v: …}` and its JSON, and Kotlin's
/// `Cookie(name=cf_clearance, value=…)` (Ruling 2F-56). The value goes. A
/// placeholder is such a name too (Ruling 2E-86), as it is for
/// [_cloudflareCookie]: a settings text can be a Cloudflare cookie's name,
/// and over-redacting after it is the safe direction.
final RegExp _cloudflareRecordByName = RegExp(
  r'''(?<![A-Za-z0-9_])(["']?(?:name|n)["']?[ \t]*[:=][ \t]*["']?'''
  '(?:$_cloudflareNames|$_held)'
  r'''["']?[ \t]*,[ \t]*["']?(?:value|v)["']?[ \t]*[:=][ \t]*)'''
  '$_recordValue',
  caseSensitive: false,
);

/// The same record, value first: `{"value":"…","name":"__cf_bm"}`. A
/// placeholder is a name here too, as in [_cloudflareRecordByName].
final RegExp _cloudflareRecordByValue = RegExp(
  r'''(?<![A-Za-z0-9_])(["']?(?:value|v)["']?[ \t]*[:=][ \t]*)'''
  '$_recordValue'
  r'''(?=["']?[ \t]*,[ \t]*["']?(?:name|n)["']?[ \t]*[:=][ \t]*["']?'''
  '(?:$_cloudflareNames|$_held)'
  r'(?![A-Za-z0-9_]))',
  caseSensitive: false,
);

/// `name=value` pairs whose name looks like a credential, in a URL query, a
/// header dump, a JSON body or a `toString()`. The value stops at the first
/// character that cannot be part of one.
///
/// The match starts at the keyword (Ruling 2E-75). The name's characters
/// before it never decided a match, as there could be none, nor where its
/// value was; they only moved the match's start back, and the text before a
/// match is written back as it is. Reading up to 40 of them and trying the
/// keywords at each took 2.8 s over 100,000 characters (re-check 6).
///
/// The `{0,40}` bound on the name after the keyword is not cosmetic. An
/// unbounded `*` there backtracks quadratically over a long line - measured
/// at 8.3 s for one 20 KB log message, on the UI thread - against 43 ms
/// bounded.
///
/// A placeholder is a keyword too, and a piece of the name after one: a
/// settings text a caller's scrub took out can be the name (Ruling 2E-75).
///
/// A list or a map with nothing in it is no value: `"tokens":[]` stays whole.
final RegExp _secretAssignment = RegExp(
  '((?:$credentialNames|$_held)(?:$_held|[A-Za-z0-9_.\\-]){0,40})'
  r'''(["']?\s*[:=]\s*)(["']?)(?![{\[]\s*[}\]](?![^\s"'\\&,;}\)\]]))([^\s"'&,;}\)\]]+)\3''',
  caseSensitive: false,
);

/// [_secretAssignment]'s names before `%3D`, an `=` percent-encoded, in
/// either case (plan 3A, Task 3A-8's fix round): the same name, quotes and
/// value, with that separator alone. An address carried in another's query,
/// such as a redirect's target or a block page's, writes its own query so,
/// and dart:io's failure text quotes such an address whole. The value then
/// runs on through the encoded rest of that query, to the first character
/// that can't be part of one: more goes, the safe direction.
///
/// It is a pass of its own, run after [_secretAssignment] (the final fix
/// wave, item 20). As an alternative of that pattern it made a match start
/// earlier, at a name before `%3D`, whose value could swallow a second name:
/// matching resumed past it, so that name's separator and secret were never
/// read (`api_key%3Dxsecret: S` kept its `S`). Run after it, the plain pass
/// takes out what it always took, and this one can only take out more. Its
/// names are [_secretAssignment]'s, so [_credentialWord] holds for it too.
final RegExp _encodedSecretAssignment = RegExp(
  '((?:$credentialNames|$_held)(?:$_held|[A-Za-z0-9_.\\-]){0,40})'
  r'''(["']?\s*%3D\s*)(["']?)([^\s"'&,;}\)\]]+)\3''',
  caseSensitive: false,
);

/// The names [_secretAssignment] knows a credential by.
@internal
const String credentialNames =
    r'api[_-]?key|apikey|access[_-]?token|refresh[_-]?token|id[_-]?token|'
    r'auth[_-]?token|client[_-]?secret|authorization|password|passwd|token|'
    r'secret|signature|session_id';

/// `Authorization: Bearer xxx` style credentials, where the name is gone by the
/// time the value is printed. The token reads a placeholder as part of it
/// ([_heldRun]).
///
/// A placeholder stands for the scheme word too (Ruling 2E-75), in groups 3
/// and 4: then the token is all of its run, and is no credential's name. A
/// run that ends in `=` with a value right after it, as `password="x"` or
/// `api_key={x}`, is a name and its separator (Ruling 2E-85), and so is a
/// run with a separator after it, read as the name patterns read one (a
/// quote, spaces, then `:` or `=`), when it holds a credential's word
/// ([_bearerAfterPlaceholder]). Each is left to [_secretAssignment] and
/// [_cookieField], so `user=<redacted> password = VALUE` and
/// `login <redacted> password="VALUE"` keep their value out. A run with a
/// separator after it that holds no such word is the token.
///
/// A run that ends in a scheme word, or in a placeholder after `.`, `-`,
/// `/`, `+` or `=`, with a token after it (spaces, then a run that holds a
/// placeholder or 8 token characters), is no token either (Ruling 2E-88):
/// the match is refused, so the scheme word, or that placeholder, takes the
/// token. `<redacted> X-Plex-Token TOKEN` keeps the header's name and loses
/// its token, as the redaction with no secrets does, and
/// `<redacted> xy.Basic =VALUE` loses its value. A placeholder right after a
/// real scheme word is that word's token, so a token after it stays:
/// `Bearer <redacted> TOKEN` (re-check 8, accepted).
final RegExp _bearerToken = RegExp(
  r'\b(Bearer|Basic|Token)\s+'
  '($_bearerTokenRun)'
  '|($_held)'
  r'\s+'
  '($_bearerTokenRun)'
  '(?!$_bearerCharacter|$_held)'
  r'(?!(?<==)\S)'
  '(?!(?<=\\b(?:Bearer|Basic|Token)|[.\\-+/=]$_held)\\s+(?=$_bearerCharacter*$_held|$_bearerCharacter{8}))',
  caseSensitive: false,
);

/// A separator right after a run, as the name patterns read one: a quote,
/// spaces, then `:` or `=`.
final RegExp _separatorAfter = RegExp(r'''["']?\s*[:=]''');

/// What [_bearerToken]'s placeholder alternative, [match], becomes, with
/// [mark] for a token taken out (Ruling 2E-85): the run with a separator
/// after it is left as it is when it holds a credential's word, a name the
/// name patterns read next; any other run is the token. Each run is read
/// once, so this stays linear.
String _bearerAfterPlaceholder(Match match, String mark) {
  if (_separatorAfter.matchAsPrefix(match.input, match.end) != null &&
      _credentialWord.hasMatch(match[4]!)) {
    return match[0]!;
  }
  return '${match[3]} $mark';
}

/// A bearer token's character.
const String _bearerCharacter = r'[A-Za-z0-9._\-+/=]';

/// A bearer token: at least 8 of its characters, or a run holding a
/// placeholder.
final String _bearerTokenRun = _heldRun(_bearerCharacter, 8);

/// Every JWT in [text] taken out whole, as [placeholder]: `eyJ` where a word
/// starts, a part of [_isBase64Url] characters and placeholders that is at
/// least 5 characters long or holds a placeholder, `.`, another such part,
/// `.`, and a third part, maybe empty (Ruling 2E-75).
///
/// These are the answers of the pattern it replaced,
/// `\beyJ(?=c*P|c{5})c*(?:Pc*)*\.(?=c*P|c{5})c*(?:Pc*)*\.c*(?:Pc*)*` with
/// `c` a base64url character and `P` the placeholder. That pattern read the
/// rest of a part's run at every `eyJ` and gave it back when no `.` came: a
/// 64 KiB error text of `eyJ-` over and over held the UI isolate for 20 s.
/// Since `.` is no part's character, a part can only end where its run does,
/// so one backward pass finds, for every place, where the run that starts
/// there ends and where its characters alone end; each `eyJ` is then read in
/// a constant time.
String _redactJsonWebTokens(
  String text, [
  String placeholder = kRedactedPlaceholder,
]) {
  var at = text.indexOf('eyJ');
  if (at < 0) return text;
  final length = text.length;
  // Where the run of base64url characters and whole placeholders starting
  // at each place ends, and where its first stretch of characters ends.
  final runEnd = Int32List(length + 1)..[length] = length;
  final charactersEnd = Int32List(length + 1)..[length] = length;
  for (var i = length - 1; i >= 0; i--) {
    final unit = text.codeUnitAt(i);
    if (_isBase64Url(unit)) {
      runEnd[i] = runEnd[i + 1];
      charactersEnd[i] = charactersEnd[i + 1];
    } else {
      charactersEnd[i] = i;
      runEnd[i] = unit == 0x3C && text.startsWith(kRedactedPlaceholder, i)
          ? runEnd[i + kRedactedPlaceholder.length]
          : i;
    }
  }
  // Whether the part from [from] reads at least 5 characters, or a
  // placeholder right after its first characters.
  bool longEnough(int from) =>
      charactersEnd[from] - from >= 5 ||
      text.startsWith(kRedactedPlaceholder, charactersEnd[from]);
  // Where the part from [from] ends, when a `.` follows it; else -1.
  int partBeforeDot(int from) {
    if (from >= length || !longEnough(from)) return -1;
    final end = runEnd[from];
    return end < length && text.codeUnitAt(end) == 0x2E ? end : -1;
  }

  StringBuffer? out;
  var copied = 0;
  while (at >= 0) {
    var end = -1;
    if (at == 0 || !_isWordCharacter(text.codeUnitAt(at - 1))) {
      final first = partBeforeDot(at + 3);
      final second = first < 0 ? -1 : partBeforeDot(first + 1);
      if (second >= 0) end = runEnd[second + 1];
    }
    if (end < 0) {
      at = text.indexOf('eyJ', at + 1);
      continue;
    }
    (out ??= StringBuffer())
      ..write(text.substring(copied, at))
      ..write(placeholder);
    copied = end;
    at = text.indexOf('eyJ', end);
  }
  if (out == null) return text;
  return (out..write(text.substring(copied))).toString();
}

/// Whether [unit] is a JWT part's character: `[A-Za-z0-9_-]`.
bool _isBase64Url(int unit) => _isWordCharacter(unit) || unit == 0x2D;

/// Whether [unit] is a word character as a pattern's `\b` reads one:
/// `[A-Za-z0-9_]`.
bool _isWordCharacter(int unit) =>
    (unit >= 0x41 && unit <= 0x5A) ||
    (unit >= 0x61 && unit <= 0x7A) ||
    (unit >= 0x30 && unit <= 0x39) ||
    unit == 0x5F;

/// The patterns that read a placeholder as part of a match (Rulings 2E-70
/// and 2E-75), by name, for the tests that time each alone on its worst
/// input.
@visibleForTesting
Map<String, RegExp> get debugPlaceholderPatterns => {
  'address': _address,
  'bearer': _bearerToken,
  'assignment': _secretAssignment,
  'encodedAssignment': _encodedSecretAssignment,
  'cookie': _cookieField,
  'cloudflare': _cloudflareCookie,
  'recordByName': _cloudflareRecordByName,
  'recordByValue': _cloudflareRecordByValue,
};

/// The JWT scan, for the tests that hold it to the pattern it replaced and
/// time it alone.
@visibleForTesting
String debugRedactJsonWebTokens(String text) => _redactJsonWebTokens(text);

/// How many times the patterns have run; a test resets it and reads it back.
///
/// [redactSecrets] leaves it unchanged for an entry that holds none of the
/// fifteen words its check looks for (key, token, secret, auth, pass, sign,
/// bearer, basic, eyJ, cookie, clearance, cf_, cflb, cfuvid and session_id, in any case)
/// and no placeholder, which is how a test sees the check skip them.
@visibleForTesting
int debugRedactionPasses = 0;

/// Strips anything that looks like a credential out of [input].
///
/// Applied to every entry on its way into the log buffer, because that buffer
/// is exported verbatim when a user attaches logs to a bug report. It is a
/// belt on top of the braces of not logging secrets in the first place: a
/// caller that logs a whole request URL (`.../3/movie/1?api_key=...`) or an
/// exception whose `toString()` embeds one must not be able to leak it.
///
/// An entry that holds none of these fifteen words, in any case, and no
/// placeholder, which can stand for any of them (Ruling 2E-75), is returned
/// as it is, without running a pattern: key, token, secret, auth, pass, sign,
/// bearer, basic, eyJ, cookie, clearance, cf_, cflb, cfuvid and session_id.
String redactSecrets(String input) {
  if (!_credentialWord.hasMatch(input)) return input;
  return redactSecretsUnfiltered(input);
}

/// The patterns, run on [input] whatever it holds.
///
/// This is what [redactSecrets] does once its word check passes. It is public
/// so a test can hold the check to it: the two must return the same text for
/// every line.
@visibleForTesting
String redactSecretsUnfiltered(String input) {
  debugRedactionPasses++;
  // Each pattern writes [mark] where it takes a credential out, and the marks
  // become placeholders at the end. A placeholder [input] holds, which a
  // caller's scrub wrote, is one the patterns read as a piece of a match or a
  // name (Rulings 2E-70 and 2E-75); a mark is one they read as the old
  // patterns read their own placeholder. So a text that holds none is
  // redacted as it was before they read any: `Token abcdefgh1: x` keeps its
  // `x`, where the placeholder the bearer pattern wrote would be a name.
  final free = _markFor(input);
  // An input that holds all 32 noncharacters is read with them as U+FFFD, so
  // a mark exists and no pattern reads its own output as a name: it fails
  // closed (Ruling 2E-85). Any other input is read as it is.
  final text = free == null
      ? input.replaceAll(_noncharacters, '\uFFFD')
      : input;
  final mark = free ?? _markFor(text)!;
  // Bearer first: `Authorization: Bearer xxx` would otherwise have its value
  // read as the single word `Bearer`, leaving the token itself in the clear.
  // A cookie field's whole value goes before any name inside it is read.
  String record(Match m) =>
      m[2] == null ? '${m[1]}$mark' : '${m[1]}${m[2]}$mark${m[2]}';
  final redacted = text
      .replaceAllMapped(
        _bearerToken,
        (Match m) =>
            m[1] != null ? '${m[1]} $mark' : _bearerAfterPlaceholder(m, mark),
      )
      .replaceAllMapped(
        _cookieField,
        (Match m) => m[3] == null
            ? '${m[1]}${m[2]}$mark'
            : '${m[1]}${m[2]}${m[3]}$mark${m[3]}',
      )
      .replaceAllMapped(_cloudflareRecordByName, record)
      .replaceAllMapped(_cloudflareRecordByValue, record)
      .replaceAllMapped(
        _cloudflareCookie,
        (Match m) => '${m[1]}${m[2]}${m[3]}$mark',
      )
      .replaceAllMapped(
        _secretAssignment,
        (Match m) => '${m[1]}${m[2]}${m[3]}$mark${m[3]}',
      )
      // The encoded separator after the plain one, never with it: see
      // [_encodedSecretAssignment].
      .replaceAllMapped(
        _encodedSecretAssignment,
        (Match m) => '${m[1]}${m[2]}${m[3]}$mark${m[3]}',
      );
  return _redactJsonWebTokens(
    redacted,
    mark,
  ).replaceAll(mark, kRedactedPlaceholder);
}

/// A character [input] lacks, one of Unicode's noncharacters U+FDD0 to
/// U+FDEF, to stand for a placeholder while the patterns run: no pattern's
/// class reads it but those that read any character, as with a
/// placeholder's `<` and `>`. Null for an input that holds all 32, which is
/// then read with them as U+FFFD ([_noncharacters], Ruling 2E-85).
String? _markFor(String input) {
  for (var unit = 0xFDD0; unit <= 0xFDEF; unit++) {
    final mark = String.fromCharCode(unit);
    if (!input.contains(mark)) return mark;
  }
  return null;
}

/// [text] with a character in place of each [kRedactedPlaceholder], and that
/// character. No pattern takes it for a credential's name, as they take a
/// placeholder, so a text that was cleaned before loses nothing more to them.
/// Whoever calls this writes the placeholder back at the end.
@internal
(String text, String mark) withMarks(String text) {
  final free = _markFor(text);
  if (free != null) return (text.replaceAll(kRedactedPlaceholder, free), free);
  // It holds all of them: read as [redactSecretsUnfiltered] reads such a text.
  final read = text.replaceAll(_noncharacters, '\uFFFD');
  final mark = _markFor(read)!;
  return (read.replaceAll(kRedactedPlaceholder, mark), mark);
}

/// The noncharacters a mark is chosen from.
final RegExp _noncharacters = RegExp('[\uFDD0-\uFDEF]');

/// An address of any scheme: the scheme (starting where a scheme can start),
/// `//` or its JSON-escaped form `\/\/`, the authority, and whatever follows it
/// up to a space or a quote; an apostrophe is one only where [_orApostrophe]
/// says so. The scheme, the authority and the rest each read
/// a placeholder as part of them ([_heldRunOf]), so a secret a caller's scrub
/// took out of an address leaves the address whole for this pattern; and a
/// scheme starts after a placeholder no more than after a letter, so a run of
/// them is read once.
final RegExp _address = RegExp(
  '(?<!$_schemeCharacter|$_held)'
  '((?:$_held|[a-z])${_heldRunOf(_schemeCharacter)})'
  r':(//|\\/\\/)'
  '(${_heldRunOf(_orApostrophe(r'''[^\s/\\?#"'<>]'''))})'
  '${_heldRunOf(_orApostrophe(r'''[^\s"'<>]'''))}',
  caseSensitive: false,
);

/// [_address] as [redactAddresses] reads it to `describe`. Two kinds of text end
/// early here and stay: a `file:` address, with its `//`, and one that was
/// described before, where the next name of a query begins. What follows either
/// is read like any other text, so that an address in it is cut too, and each
/// character is still read once. Here a scheme may also start right after an
/// encoded character (`u%3Dhttps://…`), and the slashes may be escaped twice, as
/// in a body that was put into another.
final RegExp _addressToDescribe = RegExp(
  '(?:(?<!$_schemeCharacter|$_held)|(?<=%(?:25){0,3}[0-9a-f]{2}))'
  r'(?:file:(?://|\\{1,4}/\\{1,4}/)|'
  '((?:$_held|[a-z])${_heldRunOf(_schemeCharacter)})'
  r':(//|\\{1,4}/\\{1,4}/)'
  '(${_heldRunOf(_orApostrophe(r'''[^\s/\\?#"'<>]'''))})'
  '(?:$_description(?=&)|${_heldRunOf(_orApostrophe(r'''[^\s"'<>]'''))}))',
  caseSensitive: false,
);

/// One of [characters], a class, or an apostrophe inside an address. An address
/// may hold one (`/o'brien/…`, `/items('4')/…`), and what comes after it can be a
/// token. It is the closing quote around an address only when nothing but
/// closing punctuation stands between it and a space, another quote or the end.
/// Anything else behind it is taken for more of the address, the safe direction.
String _orApostrophe(String characters) =>
    '(?:$characters|'
    r"'(?=[,;:.!?)\]}]*"
    '(?:$_held|'
    r'''\\/|[^\s"'<>\\,;:.!?)\]}])))''';

/// A character of a scheme past its first.
const String _schemeCharacter = r'[a-z0-9+.\-]';

/// Cuts every address in [text] down to its scheme and host and `/…`,
/// whatever the scheme: `https`, `ws`, a Stremio install link (`stremio://`),
/// and an address a plugin wrote with JSON-escaped slashes alike.
///
/// Userinfo, path, query and fragment go; a port stays when there is one, and
/// what looks like a key in the host gives way to `…` ([publicHostOf]). A
/// Stremio add-on's address carries the person's key in its path, which
/// [redactSecrets] cannot know to be one, so a line that may quote an address
/// goes through this first (Ruling 2B-14).
///
/// With [describe] it also says how many parts the path had, and keeps an ending
/// it knows, as the log does (plan 6F, ruling R1): `https://host/…(4).m3u8`.
/// `file:` addresses stay then, since they lead to no service, and what was cut
/// before stays as it is; another address behind either is cut all the same.
String redactAddresses(String text, {bool describe = false}) {
  if (!text.contains('://') && !text.contains(r':\')) return text;
  return text.replaceAllMapped(describe ? _addressToDescribe : _address, (m) {
    // A file's.
    if (m[1] == null) return m[0]!;
    final escaped = m[2] != '//';
    final authority = m[3]!;
    final host = _publicHostAndPort(
      authority.substring(authority.lastIndexOf('@') + 1),
    );
    final cut = '${m[1]}:${m[2]}$host${escaped ? r'\/' : '/'}…';
    if (!describe) return cut;
    final behind = m[0]!.substring(
      m[1]!.length + 1 + m[2]!.length + authority.length,
    );
    if (_described.hasMatch(behind)) return '${m[1]}:${m[2]}$host$behind';
    // What closes a sentence or a bracket round the address stays.
    var end = behind.length;
    while (end > 0 && ',;:.!?)]}'.contains(behind[end - 1])) {
      end--;
    }
    final rest = behind.substring(0, end);
    if (rest.isEmpty || rest == '/') {
      return '${m[1]}:${m[2]}$host$behind';
    }
    final parts = rest
        .split(_queryStart)
        .first
        .split(_pathJoin)
        .where((part) => part.isNotEmpty);
    final ending = parts.isEmpty
        ? null
        : _knownEnding.firstMatch(parts.last)?[0]!.toLowerCase();
    return '$cut(${parts.length})${ending ?? ''}${behind.substring(end)}';
  });
}

/// What [redactAddresses] writes for a path.
const String _description = r'\\?/…(?:\(\d+\)(?:\.[a-z0-9]+)?)?';

/// The same with the end of a sentence behind it.
final RegExp _described = RegExp(
  '^$_description'
  r'[,;:.!?)\]}]*$',
);

final RegExp _queryStart = RegExp('[?#]');
final RegExp _pathJoin = RegExp(r'\\{0,4}/');

/// The endings that say what an address led to.
final RegExp _knownEnding = RegExp(
  r'\.(?:m3u8?|mpd|mp4|m4[asv]|mkv|webm|avi|mov|ts|aac|mp3|srt|vtt|ass|ssa|sub|'
  r'json|js|xml|html?|php|txt|zip|gz|cs3|apk|dmg|exe|torrent|jpe?g|png|webp|gif)$',
  caseSensitive: false,
);

/// [host], with a port or without, as [publicHostOf] names it. An IPv6
/// address, in its brackets, stays as it is.
///
/// What stands after a colon and is no port may be a password whose `@host` was
/// forgotten: it goes, and so does what stands before it unless that is a host's
/// name by its look. So does all that stands in a bracket that holds no IPv6
/// address.
String _publicHostAndPort(String host) {
  if (host.startsWith('[')) {
    final end = host.indexOf(']');
    return end > 0 &&
            isIPv6Host(host.substring(1, end)) &&
            _port.hasMatch(host.substring(end + 1))
        ? host
        : '…';
  }
  final colon = host.indexOf(':');
  if (colon < 0 || isIPv6Host(host)) return publicHostOf(host);
  final name = host.substring(0, colon);
  final port = host.substring(colon);
  if (_port.hasMatch(port)) return '${publicHostOf(name)}$port';
  return name.contains('.') ? '${publicHostOf(name)}:…' : '…';
}

/// A port with its colon, or none, and what closes the sentence it stands in.
final RegExp _port = RegExp(r'''^(?::[0-9]{0,5})?[.,;!?)\]}']*$''');

/// [text] with secrets removed ([redactSecrets]) and addresses cut to their
/// host ([redactAddresses]), then cut to at most [max] UTF-16 code units.
///
/// [scrub], when given, takes out what only its caller knows to be secret,
/// such as a Nuvio run's own TMDB key and settings (Ruling 2E-69). It runs
/// first, on [text] as given, so a secret that one of the patterns here
/// would match only in part, up to a quote or a comma in it, is taken out
/// whole. It must replace in place and never cut: the patterns then read
/// all it gives back, and the cut comes last.
///
/// The cut never leaves half of a surrogate pair: when the unit at `max - 1`
/// is a high surrogate, the text is cut one unit shorter.
String redactAndCut(
  String text, {
  int max = 500,
  String Function(String text)? scrub,
}) {
  final clean = redactSecrets(
    redactAddresses(scrub == null ? text : scrub(text)),
  );
  if (clean.length <= max) return clean;
  final high = max > 0 && (clean.codeUnitAt(max - 1) & 0xFC00) == 0xD800;
  return clean.substring(0, high ? max - 1 : max);
}
