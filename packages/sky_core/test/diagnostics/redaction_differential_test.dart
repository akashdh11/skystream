// Ruling 2E-75's differentials. The redaction's patterns changed shape: the
// JWT pattern is a scan, the assignment pattern starts at its keyword, and a
// placeholder can stand for a name or a scheme word. Each is held here to
// what it replaced, over seeded random texts:
// - every caller's answer on a text that holds no placeholder is the old
//   redaction's, which is kept below as it was before it read any, but for a
//   key in an address's host ([_cutHost]);
// - the JWT scan's answers are the pattern's it replaced, placeholders and
//   all;
// - the assignment pattern's answers are its own with the dropped name
//   prefix put back, placeholders and all.
//
// By default each runs a sample, about 1 s in all (Ruling 2E-78): 1,000
// texts for the callers, 10,000 for the JWT scan and 1,000 for the
// assignment, 13 and 185 times what the mutants re-check 7 tried needed. With
// REDACTION_DIFFERENTIAL_FULL=1 in the environment each runs its full count:
// 30,000, 300,000 and 100,000.

import 'dart:io' show Platform;
import 'dart:math';

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

// -- The redaction before it read a placeholder (commit 8414d581) -----------

final _oldWord = RegExp(
  r'key|token|secret|auth|pass|sign|bearer|basic|eyj|cookie|clearance|cf_|cflb|cfuvid',
  caseSensitive: false,
);
final _oldCookieField = RegExp(
  r'''(?<![A-Za-z0-9_\-])((?:[A-Za-z0-9]{1,40}[-_]){0,4}(?:[A-Za-z0-9]{0,39}[a-z0-9](?=C))?[Cc][Oo][Oo][Kk][Ii][Ee][Ss]?2?)(["']?[ \t]*[:=][ \t]*)(?:(["'])(?:\\.|(?!\3)[^\\\r\n])*\3|\S[^\r\n]*)''',
);
const _cloudflareNames =
    r'(?:cf_clearance|__cf_bm|cf_chl_[A-Za-z0-9_]*|__cflb|_cfuvid)';
final _oldCloudflareCookie = RegExp(
  '($_cloudflareNames)'
  r'''(["']?[ \t]*[:=][ \t]*)(["']?)([^\s"';,&)}\]]+)''',
  caseSensitive: false,
);
const _recordValue = r'''(?:(["'])(?:\\.|(?!\2)[^\\\r\n])*\2|[^\s"',;})\]]+)''';
final _oldRecordByName = RegExp(
  r'''(?<![A-Za-z0-9_])(["']?(?:name|n)["']?[ \t]*[:=][ \t]*["']?'''
  '$_cloudflareNames'
  r'''["']?[ \t]*,[ \t]*["']?(?:value|v)["']?[ \t]*[:=][ \t]*)'''
  '$_recordValue',
  caseSensitive: false,
);
final _oldRecordByValue = RegExp(
  r'''(?<![A-Za-z0-9_])(["']?(?:value|v)["']?[ \t]*[:=][ \t]*)'''
  '$_recordValue'
  r'''(?=["']?[ \t]*,[ \t]*["']?(?:name|n)["']?[ \t]*[:=][ \t]*["']?'''
  '$_cloudflareNames'
  r'(?![A-Za-z0-9_]))',
  caseSensitive: false,
);
final _oldAssignment = RegExp(
  r'''([A-Za-z0-9_.\-]{0,40}(?:api[_-]?key|apikey|access[_-]?token|refresh[_-]?token|id[_-]?token|auth[_-]?token|client[_-]?secret|authorization|password|passwd|token|secret|signature)[A-Za-z0-9_.\-]{0,40})(["']?\s*[:=]\s*)(["']?)([^\s"'&,;}\)\]]+)\3''',
  caseSensitive: false,
);
final _oldBearer = RegExp(
  r'\b(Bearer|Basic|Token)\s+([A-Za-z0-9._\-+/=]{8,})',
  caseSensitive: false,
);
final _oldJsonWebToken = RegExp(
  r'\beyJ[A-Za-z0-9_\-]{5,}\.[A-Za-z0-9_\-]{5,}\.[A-Za-z0-9_\-]*',
);
// Not as it was in one point: it ended an address at every apostrophe, and since
// 2026-12-22 only a closing quote ends one (redact_addresses_test.dart).
const _apostrophe = r''''(?=[,;:.!?)\]}]*(?:\\/|[^\s"'<>\\,;:.!?)\]}]))''';
final _oldAddress = RegExp(
  r'(?<![a-z0-9+.\-])([a-z][a-z0-9+.\-]*):(//|\\/\\/)'
  r'''((?:[^\s/\\?#"'<>]|'''
  '$_apostrophe)*)'
  r'''(?:[^\s"'<>]|'''
  '$_apostrophe)*',
  caseSensitive: false,
);

String _oldRedactSecrets(String input) {
  if (!_oldWord.hasMatch(input)) return input;
  const p = kRedactedPlaceholder;
  String record(Match m) =>
      m[2] == null ? '${m[1]}$p' : '${m[1]}${m[2]}$p${m[2]}';
  return input
      .replaceAllMapped(_oldBearer, (m) => '${m[1]} $p')
      .replaceAllMapped(
        _oldCookieField,
        (m) => m[3] == null
            ? '${m[1]}${m[2]}$p'
            : '${m[1]}${m[2]}${m[3]}$p${m[3]}',
      )
      .replaceAllMapped(_oldRecordByName, record)
      .replaceAllMapped(_oldRecordByValue, record)
      .replaceAllMapped(_oldCloudflareCookie, (m) => '${m[1]}${m[2]}${m[3]}$p')
      .replaceAllMapped(_oldAssignment, (m) => '${m[1]}${m[2]}${m[3]}$p${m[3]}')
      .replaceAll(_oldJsonWebToken, p);
}

String _oldRedactAddresses(String text) {
  if (!text.contains('://') && !text.contains(r':\/\/')) return text;
  return text.replaceAllMapped(_oldAddress, (m) {
    final escaped = m[2] != '//';
    final authority = m[3]!;
    final host = _cutHost(authority.substring(authority.lastIndexOf('@') + 1));
    return '${m[1]}:${m[2]}$host${escaped ? r'\/' : '/'}…';
  });
}

/// The one thing that changed on purpose since (plan 6C-2): what looks like a
/// key in [host] goes too. Today's cut makes it, of an address that is nothing
/// but the host, so what is held here is where an address starts and ends;
/// public_host_test.dart and redact_addresses_test.dart hold the cut itself.
String _cutHost(String host) {
  final cut = redactAddresses('x://$host/');
  return cut.substring('x://'.length, cut.length - '/…'.length);
}

String _oldRedactAndCut(String text, {int max = 500}) {
  final clean = _oldRedactSecrets(_oldRedactAddresses(text));
  if (clean.length <= max) return clean;
  final high = max > 0 && (clean.codeUnitAt(max - 1) & 0xFC00) == 0xD800;
  return clean.substring(0, high ? max - 1 : max);
}

// -- The JWT pattern the scan replaced (Ruling 2E-70's) -----------------------

const _base64Url = r'[A-Za-z0-9_\-]';
const _held = '<redacted>';
const _run = '$_base64Url*(?:$_held$_base64Url*)*';
const _part = '(?=$_base64Url*$_held|$_base64Url{5})$_run';
final _widenedJsonWebToken = RegExp(
  r'\beyJ'
  '$_part'
  r'\.'
  '$_part'
  r'\.'
  '$_run',
);

/// A text built as a JWT is, two or three times over, each piece now and
/// then off by a little: a part of 3 to 9 characters, maybe with a
/// placeholder or half of one, a dot that may be missing or doubled, a word
/// character or not before `eyJ`.
String _jsonWebTokenLike(Random random) {
  String pick(List<String> from) => from[random.nextInt(from.length)];
  String part() {
    final out = StringBuffer();
    for (var i = 3 + random.nextInt(7); i > 0; i--) {
      out.write(
        random.nextInt(8) == 0
            ? pick(['<redacted>', '<redacte'])
            : pick(['a', 'Z', '9', '_', '-']),
      );
    }
    return out.toString();
  }

  final out = StringBuffer();
  for (var i = 1 + random.nextInt(3); i > 0; i--) {
    out
      ..write(pick(['', ' ', 'x', '>', '-', '"']))
      ..write(random.nextInt(10) == 0 ? 'eyj' : 'eyJ')
      ..write(part())
      ..write(pick(['.', '.', '.', '.', '', '..', ' ']))
      ..write(part())
      ..write(pick(['.', '.', '.', '.', '', ' ']))
      ..write(part());
  }
  return out.toString();
}

String _texts(Random random, List<String> pieces, int most, String fill) {
  final out = StringBuffer();
  for (var i = random.nextInt(most); i > 0; i--) {
    out.write(
      random.nextInt(10) == 0
          ? fill * random.nextInt(60)
          : pieces[random.nextInt(pieces.length)],
    );
  }
  return out.toString();
}

/// Whether the full counts run (REDACTION_DIFFERENTIAL_FULL=1).
final bool _full = Platform.environment['REDACTION_DIFFERENTIAL_FULL'] == '1';

/// The texts each differential reads: its sample, or its full count.
final int _callerTexts = _full ? 30000 : 1000;
final int _jwtTexts = _full ? 300000 : 10000;
final int _assignmentTexts = _full ? 100000 : 1000;

void main() {
  test("every caller's answer on a text with no placeholder is the old "
      "redaction's, over $_callerTexts seeded texts", () {
    const pieces = [
      // Addresses.
      'https://', 'http://', 'stremio://', 'wss://', 'h.invalid', 'user:pw@',
      ':8443', '/path', '/k1', '?k=v', '&x=y', '#frag', r'https:\/\/', r'\/',
      // Credentials, every spelling.
      'api_key', 'apikey', 'api-key', 'API_KEY', 'access_token', 'accessToken',
      'refresh-token', 'id_token', 'auth_token', 'client_secret',
      'Authorization', 'password', 'passwd', 'token', 'secret', 'signature',
      'key', 'my', '_', '.', '-', '=', ':', ' = ', ': ', '"', "'", '&', ',',
      ';', '}', ')', ']', '{', '[', 'abc123', 'v4l', 'x',
      // Bearer, JWT, cookies and Cloudflare's records.
      'Bearer ', 'Basic ', 'Token ', 'abcdefghij', 'dXNlcjpwYXNz==',
      'eyJhbGciOiJIUzI1NiJ9', 'eyJzdWIiOiIxIn0', 'eyJ', 'sig_-x',
      'Cookie: ', 'Set-Cookie: ', 'X-Cookie', 'requestCookies', 'cookie',
      'cf_clearance', '__cf_bm', '_cfuvid', '{"name":"cf_clearance","value":"',
      '{n: __cf_bm, v: ', '"value":"', '"name":"_cfuvid"',
      // Words and spaces.
      'ok', 'loaded', ' ', ' ', '\n', '\t', 'é',
    ];
    var redacted = 0;
    var changed = 0;
    for (var round = 0; round < _callerTexts; round++) {
      final text = _texts(Random(round), pieces, 14, 'a');
      expect(text, isNot(contains(_held)));
      final reason = 'round $round: $text';
      final secrets = redactSecrets(text);
      expect(secrets, _oldRedactSecrets(text), reason: reason);
      expect(redactAddresses(text), _oldRedactAddresses(text), reason: reason);
      for (final max in [40, 500, 1 << 20]) {
        expect(
          redactAndCut(text, max: max),
          _oldRedactAndCut(text, max: max),
          reason: '$max, $reason',
        );
      }
      if (secrets != text) redacted++;
      if (redactAndCut(text, max: 1 << 20) != text) changed++;
    }
    // ignore: avoid_print, the counts the report gives
    print(
      'callers: $_callerTexts texts, $redacted with a credential taken out, '
      '$changed changed by redactAndCut',
    );
    expect(redacted, greaterThan(_callerTexts * 3 ~/ 10));
  });

  test("the JWT scan's answers are the pattern's it replaced, over "
      '$_jwtTexts seeded texts, placeholders and all', () {
    // Mostly JWT-shaped: parts of every length about 5, with and without a
    // placeholder, a dot or not, a word character before `eyJ` or not.
    const pieces = [
      'eyJ',
      'eyJ',
      'eyJ',
      'abcd',
      'abcde',
      'ab',
      'Zz9',
      '_',
      '-',
      '.',
      '.',
      '.',
      '..',
      ' ',
      '<redacted>',
      '<redacted>',
      '<redacte',
      'x.y',
      'eyJa.',
      '12345',
      '"',
      '/',
      'Ä',
      '\n',
      '>',
      'eyJ<',
      'x',
      'eyJabcd.efghi.',
    ];
    var found = 0;
    for (var round = 0; round < _jwtTexts; round++) {
      final random = Random(round);
      final text = round.isEven
          ? _texts(random, pieces, 14, 'b')
          : _jsonWebTokenLike(random);
      final want = text.replaceAll(_widenedJsonWebToken, kRedactedPlaceholder);
      expect(
        debugRedactJsonWebTokens(text),
        want,
        reason: 'round $round: $text',
      );
      if (want != text) found++;
    }
    // ignore: avoid_print, the counts the report gives
    print('JWT scan: $_jwtTexts texts, $found with a JWT');
    expect(found, greaterThan(_jwtTexts ~/ 15));
  });

  test("the assignment pattern's answers are its own with the name's prefix "
      'put back, over $_assignmentTexts seeded texts, placeholders '
      'and all', () {
    final pattern = debugPlaceholderPatterns['assignment']!;
    final withPrefix = RegExp(
      '([A-Za-z0-9_.\\-]{0,40}${pattern.pattern.substring(1)}',
      caseSensitive: false,
    );
    String redact(RegExp by, String text) => text.replaceAllMapped(
      by,
      (m) => '${m[1]}${m[2]}${m[3]}$kRedactedPlaceholder${m[3]}',
    );
    const pieces = [
      'api_key',
      'apikey',
      'api-key',
      'API_KEY',
      'access_token',
      'accessToken',
      'refresh-token',
      'id_token',
      'auth_token',
      'client_secret',
      'Authorization',
      'password',
      'passwd',
      'token',
      'secret',
      'signature',
      'x',
      'my',
      '_',
      '.',
      '-',
      'a1',
      'tok',
      'en',
      '=',
      ':',
      ' = ',
      ': ',
      '"',
      "'",
      '&',
      ',',
      ';',
      '}',
      ')',
      ']',
      ' ',
      '\n',
      '\t',
      'v4l',
      'abc123',
      '<redacted>',
      '<redacted>',
      'key',
      'Bearer ',
      '{',
      '[',
      'eyJ',
      '/',
      '?',
      '%',
    ];
    var matched = 0;
    var withoutPlaceholder = 0;
    for (var round = 0; round < _assignmentTexts; round++) {
      final text = _texts(Random(round), pieces, 16, 'q');
      final want = redact(withPrefix, text);
      expect(redact(pattern, text), want, reason: 'round $round: $text');
      if (want != text) matched++;
      if (!text.contains(_held)) {
        withoutPlaceholder++;
        expect(redact(_oldAssignment, text), want, reason: 'round $round');
      }
    }
    // ignore: avoid_print, the counts the report gives
    print(
      'assignment: $_assignmentTexts texts, $matched redacted, '
      '$withoutPlaceholder with no placeholder held to the old pattern too',
    );
    expect(matched, greaterThan(_assignmentTexts ~/ 10));
  });
}
