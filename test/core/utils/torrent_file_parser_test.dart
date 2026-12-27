import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/utils/torrent_file_parser.dart';

/// [value] bencoded: ints, strings, lists, and maps with their keys sorted.
List<int> _bencode(Object value) => switch (value) {
  int() => utf8.encode('i${value}e'),
  String() => [
    ...utf8.encode('${utf8.encode(value).length}:'),
    ...utf8.encode(value),
  ],
  List() => [
    ...utf8.encode('l'),
    for (final item in value) ..._bencode(item as Object),
    ...utf8.encode('e'),
  ],
  Map() => [
    ...utf8.encode('d'),
    for (final key in value.keys.cast<String>().toList()..sort()) ...[
      ..._bencode(key),
      ..._bencode(value[key] as Object),
    ],
    ...utf8.encode('e'),
  ],
  _ => throw ArgumentError.value(value),
};

const _info = <String, Object>{
  'length': 129241752,
  'name': 'Sintel',
  'piece length': 131072,
  'pieces': '01234567890123456789',
};

/// The infohash of [_info]: the SHA-1 of its bencoded bytes.
final _hash = sha1.convert(_bencode(_info)).toString();

/// Writes [torrent] as a `.torrent` file and returns its path.
String _write(Map<String, Object> torrent) {
  final dir = Directory.systemTemp.createTempSync('torrent_file_parser_test');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/sintel.torrent')
    ..writeAsBytesSync(_bencode(torrent));
  return file.path;
}

void main() {
  test("keeps a .torrent's trackers, announce first, each once", () async {
    const opentrackr = 'udp://tracker.opentrackr.org:1337/announce';
    // A private tracker's passkey: DHT is off for such a torrent, so its
    // tracker is the only way to peers.
    const private = 'https://tracker.example/announce?passkey=abc&x=1';
    const webtorrent = 'wss://tracker.webtorrent.dev';
    final path = _write({
      'announce': opentrackr,
      'announce-list': [
        [opentrackr, private],
        [webtorrent],
      ],
      'info': _info,
    });
    expect(
      await TorrentFileParser.getMagnetLink(path),
      'magnet:?xt=urn:btih:$_hash&dn=Sintel'
      '&tr=udp%3A%2F%2Ftracker.opentrackr.org%3A1337%2Fannounce'
      '&tr=https%3A%2F%2Ftracker.example%2Fannounce%3Fpasskey%3Dabc%26x%3D1'
      '&tr=wss%3A%2F%2Ftracker.webtorrent.dev',
    );
  });

  test('a .torrent with no trackers gives the bare magnet', () async {
    final path = _write({'info': _info});
    expect(
      await TorrentFileParser.getMagnetLink(path),
      'magnet:?xt=urn:btih:$_hash&dn=Sintel',
    );
  });
}
