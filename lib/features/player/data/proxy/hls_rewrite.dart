/// Rewriting an HLS playlist so that everything it names comes back through
/// the proxy (plan NP-05).
///
/// The text is gone through once, and only the addresses in it are replaced,
/// and the tags that could give the proxy's own address away: everything else
/// stays byte for byte, and a live playlist of thousands of segments, which
/// comes every few seconds, costs a weak TV little.
library;

import 'proxy_addresses.dart';

/// [playlist] with every address in it replaced by what [through] gives for
/// it.
///
/// [base] is the address the playlist came from, after redirects. [through]
/// gets each address in full, and whether it stood on a line of its own
/// ([segment]) or in a tag's `URI="…"`. Where it gives null the address stays
/// as it is written, and so does one it never gets: an empty one, and one
/// that [resolveProxyable] has no answer for.
///
/// A variable (`{$name}`) that the playlist defines itself is filled in
/// first. One that it imports is known only to the player: an address that
/// holds one goes to [throughText] instead, in full and with the variable in
/// it. It stays as it is written where that gives null, and where the variable
/// may be what names the server.
///
/// Throws a [FormatException] when the playlist would grow past
/// [longestRewritten]. As it came it must not go to a player: the address it
/// has from the proxy holds the proxy's token, and a playlist can make it tell
/// that to any server. See [_Variables.define] and [_steering].
String rewriteHls(
  String playlist, {
  required Uri base,
  required String? Function(Uri absolute, {required bool segment}) through,
  String? Function(String absoluteText)? throughText,
}) {
  final variables = _Variables(base);
  // Few playlists hold the word. In one that does, a definition counts wherever
  // it begins on its line: a player takes away more in front of a tag than
  // `trimLeft` does, a control character for one.
  final asksForQuery = playlist.contains(_query);
  final steers = playlist.contains(_steering);
  final out = StringBuffer();
  // How much of the playlist is in [out].
  var copied = 0;

  void put(int from, int to, String text) {
    final rest = playlist.length - to;
    final length = out.length + (from - copied) + text.length + rest;
    if (length > longestRewritten) throw _refused;
    out
      ..write(playlist.substring(copied, from))
      ..write(text);
    copied = to;
  }

  void replace(int from, int to, {required bool segment}) {
    var reference = playlist.substring(from, to).trim();
    var known = true;
    if (reference.contains(r'{$')) {
      reference = variables.fillIn(reference);
      known = !_variable.hasMatch(reference);
    }
    if (reference.isEmpty) return;
    final absolute = resolveProxyable(base, reference);
    if (absolute == null) return;
    final String? address;
    if (known) {
      address = through(absolute, segment: segment);
    } else {
      final text = _withVariables(absolute, reference);
      address = text == null ? null : throughText?.call(text);
    }
    if (address != null) put(from, to, address);
  }

  var start = 0;
  while (start < playlist.length) {
    final end = _endOfLine(playlist, start);
    final line = playlist.substring(start, end);
    final tag = line.trimLeft();
    if (steers && line.contains(_steering)) {
      put(start, end, _asComment(line));
    } else if (tag.startsWith(_define) ||
        asksForQuery && line.contains(_define)) {
      final defined = variables.define(line);
      if (defined != line) put(start, end, defined);
    } else if (!tag.startsWith('#')) {
      replace(start, end, segment: true);
    } else {
      var at = line.indexOf(_uri);
      while (at >= 0) {
        final from = at + _uri.length;
        final to = line.indexOf('"', from);
        if (to < 0) break;
        replace(start + from, start + to, segment: false);
        at = line.indexOf(_uri, to);
      }
    }
    start = end + 1;
  }
  out.write(playlist.substring(copied));
  return out.toString();
}

/// [playlist] with its addresses as they are, but without the tags that could
/// give away the address that a player has it from. For one that the proxy
/// holds itself. Throws as [rewriteHls] does.
String safeHls(String playlist) =>
    playlist.contains(_query) || playlist.contains(_steering)
    ? rewriteHls(
        playlist,
        base: Uri.http('127.0.0.1'),
        through: (absolute, {required segment}) => null,
      )
    : playlist;

/// How many characters of a rewritten manifest are too many. Each address in
/// it grows by the proxy's own, so 8 MiB of addresses of one letter would take
/// a gigabyte. No real manifest of that size comes near this.
const int longestRewritten = 32 * 1024 * 1024;

const FormatException _refused = FormatException('The playlist grows too long');

/// Where the line of [playlist] that begins at [start] ends. A carriage return
/// ends it too: the players take a lone one for the end of a line, and a tag
/// must not hide behind it.
int _endOfLine(String playlist, int start) {
  for (var at = start; at < playlist.length; at++) {
    final char = playlist.codeUnitAt(at);
    if (char == 0x0A || char == 0x0D) return at;
  }
  return playlist.length;
}

/// How the tag begins that defines a variable.
const String _define = '#EXT-X-DEFINE';

/// What makes that variable a part of the playlist's own address.
const String _query = 'QUERYPARAM';

/// How the tag begins that names a steering server. AVPlayer and ExoPlayer ask
/// that one now and then which servers to use, and it can tell them to put
/// another host into the playlist's addresses. Those are the proxy's here, with
/// the token in them. So the tag goes out as a comment, and the player chooses
/// among the servers that the playlist itself names.
const String _steering = '#EXT-X-CONTENT-STEERING';

/// [line] with every tag in it made a comment.
String _asComment(String line) => line.replaceAll('#EXT', '# EXT');

/// What comes before an address in a tag. A quote ends it.
const String _uri = 'URI="';

/// A variable. The draft sets no limit to its name, but in a text of megabytes
/// a pattern without one runs out of stack.
final RegExp _variable = RegExp(r'\{\$([a-zA-Z0-9_-]{1,1000})\}');

/// A variable in a [Uri], which escapes the braces.
final RegExp _escapedVariable = RegExp(r'%7B\$([a-zA-Z0-9_-]{1,1000})%7D');

/// [absolute], which is where [reference] leads, with its variables as the
/// player looks for them. Null when one of them may be what names the server.
String? _withVariables(Uri absolute, String reference) {
  if (reference.startsWith(r'{$') ||
      _escapedVariable.hasMatch(absolute.authority)) {
    return null;
  }
  return '$absolute'.replaceAllMapped(
    _escapedVariable,
    (variable) => '{\$${variable[1]}}',
  );
}

/// The variables that a playlist has defined so far, as the draft of RFC
/// 8216bis has them (4.3, 4.4.2.3 and 6.3.1).
class _Variables {
  _Variables(this._base);

  /// Where the playlist came from.
  final Uri _base;

  late final Map<String, String> _parameters = _parametersOf(_base);
  final Map<String, String> _values = {};

  /// How many characters have been filled in, whatever became of them.
  int _filled = 0;

  /// [text] with the variables that are known so far filled in. What comes in
  /// that way is not gone through again.
  String fillIn(String text) => text.replaceAllMapped(_variable, (variable) {
    final value = _values[variable[1]!];
    if (value == null) return variable[0]!;
    // Before the text is put together: one line can stand for gigabytes.
    _filled += value.length;
    if (_filled > longestRewritten) throw _refused;
    return value;
  });

  /// Takes in the `EXT-X-DEFINE` on [line], and gives it as it has to go out.
  ///
  /// No `QUERYPARAM` is left to the player. It would look in the address that
  /// it asked for, which is the proxy's, and an address in the playlist could
  /// then carry the proxy's own token to any server. So the line becomes a
  /// `VALUE`; or a comment, when the parameter isn't there, no `VALUE` can hold
  /// it, or the line isn't written as the draft has it: the players read more
  /// spellings than [_quotedIn] does.
  String define(String line) {
    final attributes = _quotedIn(line);
    final name = attributes['NAME'];
    final value = attributes['VALUE'];
    if (name != null && value != null) _values[name] = fillIn(value);
    if (!line.contains(_query)) return line;
    final parameter = attributes[_query];
    final given = _parameters[parameter];
    if (parameter != null && given != null) _values[parameter] = given;
    return name != null ||
            given == null ||
            given.isEmpty ||
            given.contains(_notInValue)
        ? _asComment(line)
        : '#EXT-X-DEFINE:NAME="$parameter",VALUE="$given"';
  }
}

/// The attributes of the tag on [line] that are in quotes, by their names.
Map<String, String> _quotedIn(String line) {
  final values = <String, String>{};
  var at = line.indexOf(':') + 1;
  while (true) {
    final open = line.indexOf('="', at);
    final close = open < 0 ? -1 : line.indexOf('"', open + 2);
    if (close < 0) return values;
    final name = line.substring(at, open);
    values[name.substring(name.lastIndexOf(',') + 1).trim()] = line.substring(
      open + 2,
      close,
    );
    at = close + 1;
  }
}

/// The parameters in the query of [address], decoded: the first of each name.
Map<String, String> _parametersOf(Uri address) {
  final parameters = <String, String>{};
  for (final part in address.query.split('&')) {
    final equals = part.indexOf('=');
    if (equals < 0) continue;
    final String value;
    try {
      // `Uri.queryParameters` would take a plus for a space.
      value = Uri.decodeComponent(part.substring(equals + 1));
    } on FormatException {
      continue;
    }
    parameters.putIfAbsent(part.substring(0, equals), () => value);
  }
  return parameters;
}

/// What a `VALUE` can't hold: a quote, a control character, and what a player
/// would take for a variable. It can't be empty either: the draft allows it,
/// but AVPlayer and ExoPlayer refuse the playlist.
final RegExp _notInValue = RegExp(r'["\x00-\x1F\x7F-\x9F]|\{\$');
