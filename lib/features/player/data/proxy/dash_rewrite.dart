/// Rewriting a DASH manifest so that everything it names comes back through
/// the proxy (plan NP-05).
///
/// The text is gone through once, and only the addresses in it are replaced:
/// everything else stays byte for byte. No pattern looks for the end of a
/// tag or a comment, because in a broken text each one would search to the
/// very end, and a weak TV gets a live manifest every few seconds.
library;

import 'hls_rewrite.dart';
import 'proxy_addresses.dart';

/// [manifest] with every address in it pointed at the proxy.
///
/// - Every `BaseURL` and `Location` is resolved against the level above it,
///   and replaced by what [through] gives. Above the first level is [base]:
///   the address the manifest came from, after redirects.
/// - An address in an attribute is replaced too, when it names its server or
///   starts at that server's root. One with a `$…$` token in it is no address
///   yet, so it isn't parsed: [throughText] gives what replaces it, or null
///   where it stays.
/// - One that is relative to a folder stays: the player resolves it against a
///   `BaseURL`, and those lead to the proxy.
/// - An `MPD` without a `BaseURL` of its own gets one, for the manifest's
///   folder.
///
/// Throws a [FormatException], which names nothing from the text, when it is
/// no well-formed MPD, or would grow past [longestRewritten].
String rewriteDash(
  String manifest, {
  required Uri base,
  required String Function(Uri absolute) through,
  required String? Function(String absoluteText) throughText,
}) {
  final xml = _Scanner(manifest);
  var piece = xml.next();
  while (piece == _Piece.text) {
    piece = xml.next();
  }
  if (piece != _Piece.startTag || xml.localName != 'MPD') throw _refused;

  final top = _Level(xml.name, base);
  final levels = [top];
  final topEnd = xml.to;
  // What follows the MPD's start tag, and how much of the manifest is in it.
  final out = StringBuffer();
  var copied = topEnd;

  void replace(int from, int to, String text) {
    final rest = manifest.length - to;
    final length = topEnd + out.length + (from - copied) + text.length + rest;
    if (length > longestRewritten) throw _refused;
    out
      ..write(manifest.substring(copied, from))
      ..write(text);
    copied = to;
  }

  /// Reads the `BaseURL` or `Location` whose start tag [xml] is at, and
  /// points it at the proxy. The address it named, or null when it stays
  /// because the proxy could never ask for it.
  Uri? replaceElement(Uri above, {required bool empty}) {
    final name = xml.name;
    final start = xml.to;
    final address = StringBuffer();
    final texts = <(int, int)>[];
    if (!empty) {
      for (var piece = xml.next(); piece != _Piece.endTag; piece = xml.next()) {
        final text = manifest.substring(xml.from, xml.to);
        address.write(switch (piece) {
          _Piece.text => _unescape(text),
          _Piece.cdata => text.substring(
            _cdataStart.length,
            text.length - _cdataEnd.length,
          ),
          _ => throw _refused,
        });
        texts.add((xml.from, xml.to));
      }
      if (xml.name != name) throw _refused;
    }
    final written = address.toString().trim();
    final absolute = resolveProxyable(above, written);
    if (absolute == null) return null;
    final proxied = through(absolute);
    if (proxied == written) return absolute;
    if (empty) {
      replace(start - 2, start, '>${_escape(proxied)}</$name>');
    } else {
      // First in its element: FFmpeg passes over an address that comes after
      // a comment, and over one inside CDATA.
      replace(start, start, _escape(proxied));
      for (final (from, to) in texts) {
        replace(from, to, '');
      }
    }
    return absolute;
  }

  while (levels.isNotEmpty) {
    final piece = xml.next();
    final level = levels.last;
    if (piece == _Piece.endTag) {
      if (xml.name != level.name) throw _refused;
      levels.removeLast();
    } else if (piece == _Piece.startTag || piece == _Piece.emptyTag) {
      final empty = piece == _Piece.emptyTag;
      final name = xml.localName;
      if (name == 'BaseURL') {
        final absolute = replaceElement(level.above, empty: empty);
        level.own ??= absolute;
        continue;
      }
      if (name == 'Location') {
        replaceElement(level.above, empty: empty);
        continue;
      }
      final addresses = _addresses[name];
      if (addresses != null) {
        xml.forEachAttribute((attribute, from, to) {
          if (!addresses.contains(attribute)) return;
          final written = _unescape(manifest.substring(from, to)).trim();
          if (!_fromServer.hasMatch(written)) return;
          final String? proxied;
          if (written.contains(r'$')) {
            proxied = throughText(level.withServer(written));
          } else {
            final absolute = resolveProxyable(level.base, written);
            proxied = absolute == null ? null : through(absolute);
          }
          if (proxied == null || proxied == written) return;
          replace(from, to, _escape(proxied));
        });
      }
      if (!empty) {
        if (levels.length == _deepest) throw _refused;
        levels.add(_Level(xml.name, level.base));
      }
    }
  }
  out.write(manifest.substring(copied));

  final head = manifest.substring(0, topEnd);
  if (top.own != null) return '$head$out';
  final prefix = top.name.substring(0, top.name.length - 'MPD'.length);
  final baseUrl = '${prefix}BaseURL';
  final folder = _escape(through(base.resolve('.')));
  return '$head\n  <$baseUrl>$folder</$baseUrl>$out';
}

/// The attributes that hold an address, by their element.
const Map<String, Set<String>> _addresses = {
  'SegmentTemplate': {'media', 'initialization', 'index', 'bitstreamSwitching'},
  'SegmentURL': {'media', 'index'},
  'Initialization': {'sourceURL'},
  'RepresentationIndex': {'sourceURL'},
  'BitstreamSwitching': {'sourceURL'},
};

/// The start of an address that names its server, or starts at that server's
/// root. Under the proxy's address the latter would lose its server.
final RegExp _fromServer = RegExp('^(?:https?:/)?/', caseSensitive: false);

/// How deep elements may stand in each other: as deep as libxml2 reads them.
/// A real manifest has some eight levels.
const int _deepest = 256;

const FormatException _refused = FormatException(
  'Not an MPD that can be rewritten',
);

/// An element that is open.
class _Level {
  _Level(this.name, this.above);

  final String name;

  /// What its own `BaseURL`s are relative to.
  final Uri above;

  /// Its first `BaseURL`. Any beside it names the same files elsewhere.
  Uri? own;

  /// What everything else in it is relative to.
  Uri get base => own ?? above;

  /// [reference], which matches [_fromServer], with the server's name.
  String withServer(String reference) {
    if (reference.startsWith('//')) return '${base.scheme}:$reference';
    if (!reference.startsWith('/')) return reference;
    return '${base.scheme}://${base.authority}$reference';
  }
}

/// The parts of an XML text that matter here.
enum _Piece { text, cdata, startTag, emptyTag, endTag }

const String _cdataStart = '<![CDATA[';
const String _cdataEnd = ']]>';

/// Goes through an XML text from its start to its end, and never back.
class _Scanner {
  _Scanner(this.xml);

  final String xml;

  /// Where the piece that [next] gave starts and ends.
  int from = 0;
  int to = 0;

  /// The name of the last tag, as it is written.
  String name = '';

  /// [name] without its prefix.
  String get localName => name.substring(name.indexOf(':') + 1);

  /// The next piece. Comments, instructions and declarations are passed over.
  /// Throws at the end of the text: whoever still asks has something open.
  _Piece next() {
    while (true) {
      from = to;
      if (from == xml.length) throw _refused;
      if (xml.codeUnitAt(from) != _less) {
        final tag = xml.indexOf('<', from);
        to = tag < 0 ? xml.length : tag;
        return _Piece.text;
      }
      if (xml.startsWith('!', from + 1)) {
        if (xml.startsWith('<!--', from)) {
          to = _after('-->', from + 4);
        } else if (xml.startsWith(_cdataStart, from)) {
          to = _after(_cdataEnd, from + _cdataStart.length);
          return _Piece.cdata;
        } else {
          // The declarations between a doctype's brackets come next, each by
          // itself, and its end is only text.
          to = _tagEnd(from + 2, orBracket: true);
        }
      } else if (xml.startsWith('?', from + 1)) {
        to = _after('?>', from + 2);
      } else {
        return _tag();
      }
    }
  }

  _Piece _tag() {
    to = _tagEnd(from + 1);
    final isEnd = xml.codeUnitAt(from + 1) == _slash;
    final start = from + (isEnd ? 2 : 1);
    final end = _nameEnd(start);
    if (end == start) throw _refused;
    name = xml.substring(start, end);
    if (isEnd) return _Piece.endTag;
    return xml.codeUnitAt(to - 2) == _slash ? _Piece.emptyTag : _Piece.startTag;
  }

  /// Gives [use] each attribute of the tag that [next] gave: its name, and
  /// where its value stands between its quotes.
  void forEachAttribute(void Function(String name, int from, int to) use) {
    final end = xml.codeUnitAt(to - 2) == _slash ? to - 2 : to - 1;
    var at = _pastSpace(from + 1 + name.length);
    while (at < end) {
      final nameEnd = _nameEnd(at);
      final attribute = xml.substring(at, nameEnd);
      at = _pastSpace(nameEnd);
      if (xml.codeUnitAt(at) != _equals) throw _refused;
      at = _pastSpace(at + 1);
      if (!_isQuote(xml.codeUnitAt(at))) throw _refused;
      // The quotes that [_tagEnd] saw, so this one closes inside the tag.
      final close = _after(xml[at], at + 1);
      use(attribute, at + 1, close - 1);
      at = _pastSpace(close);
    }
  }

  int _after(String mark, int at) {
    final found = xml.indexOf(mark, at);
    if (found < 0) throw _refused;
    return found + mark.length;
  }

  /// Past the first `>` from [at] on, or the first `[` too with [orBracket],
  /// that stands outside quotes.
  int _tagEnd(int at, {bool orBracket = false}) {
    while (at < xml.length) {
      final char = xml.codeUnitAt(at);
      if (char == _greater || (orBracket && char == _bracket)) return at + 1;
      at = _isQuote(char) ? _after(xml[at], at + 1) : at + 1;
    }
    throw _refused;
  }

  int _nameEnd(int at) {
    while (!_endsName(xml.codeUnitAt(at))) {
      at++;
    }
    return at;
  }

  int _pastSpace(int at) {
    while (_isSpace(xml.codeUnitAt(at))) {
      at++;
    }
    return at;
  }
}

const int _less = 0x3C;
const int _greater = 0x3E;
const int _slash = 0x2F;
const int _equals = 0x3D;
const int _bracket = 0x5B;

bool _isQuote(int char) => char == 0x22 || char == 0x27;

bool _isSpace(int char) =>
    char == 0x20 || char == 0x0A || char == 0x0D || char == 0x09;

bool _endsName(int char) =>
    char == _greater ||
    char == _slash ||
    char == _equals ||
    _isQuote(char) ||
    _isSpace(char);

/// `&#47;`, `&#x2F;` or `&amp;`. XML sets no limit to their length, but in a
/// text of megabytes a pattern without one runs out of stack.
final RegExp _reference = RegExp(
  '&(?:#([0-9]{1,99})|#x([0-9a-fA-F]{1,99})|([a-zA-Z_:][a-zA-Z0-9_:.-]{0,99}));',
);

const Map<String, String> _entities = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
};

/// What [text] stands for in XML. A `&` by itself, as in an address nobody
/// escaped, is itself.
String _unescape(String text) {
  if (!text.contains('&')) return text;
  return text.replaceAllMapped(_reference, (match) {
    final name = match[3];
    if (name != null) return _entities[name] ?? (throw _refused);
    final hex = match[2];
    final char = hex == null
        ? int.tryParse(match[1]!)
        : int.tryParse(hex, radix: 16);
    if (char == null || char > 0x10FFFF) throw _refused;
    return String.fromCharCode(char);
  });
}

/// [text] as it is written in XML, inside an element or an attribute.
String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
