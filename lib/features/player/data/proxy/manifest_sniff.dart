/// What an answer is, by how it starts: never by its address or its type. A
/// playlist at a `.php` address is a playlist (plan NP-05).
library;

import 'dart:convert';

enum ManifestKind { none, hls, dash }

const String _firstTag = '#EXTM3U';

/// What [head], the first bytes of an answer, is the start of.
ManifestKind sniffManifest(List<int> head) {
  // Every segment of a stream comes by here: its first byte settles it.
  if (!couldBeManifest(head)) return ManifestKind.none;
  final text = visibleText(head);
  if (text.startsWith('#')) {
    return text.startsWith(_firstTag) ? ManifestKind.hls : ManifestKind.none;
  }
  final root = _rootName(text);
  return root == 'MPD' || root.endsWith(':MPD')
      ? ManifestKind.dash
      : ManifestKind.none;
}

/// Whether more bytes could still make [head] a manifest: nothing but blanks so
/// far, or a start with `#` or `<`. Media starts with neither, so its first
/// piece ends the wait.
bool couldBeManifest(List<int> head) {
  final start = _textStart(head);
  return start == head.length || head[start] == 0x23 || head[start] == 0x3C;
}

/// Whether [head] may still turn out a playlist, whatever is in it so far: it
/// is all blank, or ends in the middle of the first tag.
bool endsBeforePlaylist(List<int> head) {
  final text = visibleText(head);
  return text != _firstTag && _firstTag.startsWith(text);
}

/// [head] from the first letter on that can be seen, a letter for each byte.
String visibleText(List<int> head) =>
    latin1.decode(head.sublist(_textStart(head)), allowInvalid: true);

/// Where the text of [head] starts: after everything that can't be seen.
/// ExoPlayer passes over all white space there is before a playlist, and what
/// other players pass over is not known.
int _textStart(List<int> head) {
  var at = 0;
  while (at < head.length) {
    final blank = _blankAt(head, at);
    if (blank == 0) break;
    at += blank;
  }
  return at;
}

/// What can't be seen, in UTF-8, beside the control characters of ASCII: the
/// bytes before the last, and the range of the last. The last row is the byte
/// order mark.
const List<(List<int>, int, int)> _blanks = [
  ([0xC2], 0x80, 0xA0),
  ([0xE1, 0x9A], 0x80, 0x80),
  ([0xE1, 0xA0], 0x8E, 0x8E),
  ([0xE2, 0x80], 0x80, 0x8F),
  ([0xE2, 0x80], 0xA8, 0xAF),
  ([0xE2, 0x81], 0x9F, 0xAF),
  ([0xE3, 0x80], 0x80, 0x80),
  ([0xEF, 0xBB], 0xBF, 0xBF),
];

/// How many bytes the character at [at] in [head] has when it can't be seen,
/// or may turn out so when it is cut short; 0 for any other. A zero is one of
/// the others: files start with them.
int _blankAt(List<int> head, int at) {
  final first = head[at];
  if (first <= 0x20 || first == 0x7F) return first == 0 ? 0 : 1;
  if (first < 0xC2) return 0;
  for (final (before, from, to) in _blanks) {
    var same = 0;
    while (same < before.length &&
        at + same < head.length &&
        head[at + same] == before[same]) {
      same++;
    }
    if (at + same == head.length) return same;
    if (same < before.length) continue;
    final last = head[at + same];
    if (last >= from && last <= to) return same + 1;
  }
  return 0;
}

final RegExp _name = RegExp(r'[^\s/>]*');

/// The name of the first element in [xml], which may be cut short. What XML
/// allows before it is passed over: instructions, comments and a doctype.
/// Empty when it isn't there yet.
String _rootName(String xml) {
  var at = 0;
  while (at >= 0) {
    at = xml.indexOf('<', at);
    if (at < 0) break;
    if (xml.startsWith('<!--', at)) {
      at = xml.indexOf('-->', at + 4);
    } else if (xml.startsWith('<?', at)) {
      at = xml.indexOf('?>', at + 2);
    } else if (xml.startsWith('<!', at)) {
      at += 2;
    } else {
      return _name.matchAsPrefix(xml, at + 1)![0]!;
    }
  }
  return '';
}
