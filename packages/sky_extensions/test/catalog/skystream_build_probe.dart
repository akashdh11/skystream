// How much memory the building of a SkyStream listing takes (plan 6C-1): one
// plugin list of 4 MiB fetched, over a stored listing of the same size.
//
// It is no test: its name keeps it out of a run of the folder, and it proves
// nothing in a process it shares, since `ProcessInfo.maxRss` only ever grows.
// Run it alone, in this package's folder:
//
//     flutter test --no-pub test/catalog/skystream_build_probe.dart
//
// `--dart-define=WIDE=true` puts one name in another script into the list, as
// many real ones have: a text that holds it takes two bytes a character.
// `--dart-define=KEPT=true` is a check whose manifest answered 304, so the
// build also reads the stored listing; else it needs nothing of that.
//
// A small build comes first, so what a first build loads is not counted. The
// texts are written byte by byte into one buffer each: strings made on the
// way would leave the heap grown, and the build would hide in that room.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/src/catalog/skystream_listing.dart';

const _list = 'https://lists.test/plugins.json';
const _manifest =
    '{"name":"Probe","packageName":"repo.probe.test","pluginLists":["$_list"]}';

void main() {
  test('the peak of building a listing of 4 MiB', () async {
    const size = 4 * 1024 * 1024;
    await _build(_pluginList(64 * 1024, 2), _stored(64 * 1024));
    final body = _pluginList(size, 2);
    final stored = _stored(size);
    final held = ProcessInfo.currentRss;
    final before = ProcessInfo.maxRss;
    final watch = Stopwatch()..start();
    final built = await _build(body, stored);
    final took = watch.elapsedMilliseconds;
    final after = ProcessInfo.maxRss;
    expect(built.refusal, isNull);
    expect(built.refusals, [null]);
    String times(int bytes) =>
        '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB, '
        '${(bytes / body.length).toStringAsFixed(1)} times the list';
    // What this file is for.
    // ignore: avoid_print
    print(
      'the list ${body.length} B, ${built.lists.single.entries.length} '
      'entries; stored ${stored.length}; built ${built.listing.length}\n'
      'peak over the peak before: ${times(after - before)}\n'
      'peak over what was held before: ${times(after - held)}\n'
      'took $took ms',
    );
  });
}

/// The build measured: the one line that changes with the builder.
Future<SkyStreamBuiltListing> _build(Uint8List body, String stored) =>
    buildSkyStreamListing(
      manifest: _kept ? null : _bytes(_manifest),
      stored: () async => stored,
      lists: [SkyStreamListFetched(_list, body: body, etag: '"new"')],
    );

/// A plugin list of [length] bytes or a little less, as a real one looks:
/// entries of twelve short fields, at [version].
Uint8List _pluginList(int length, int version) {
  final into = _Into(length)..add('[');
  _entries(into, version, length - 1);
  into.add(']');
  return into.bytes;
}

/// A stored listing of [length] characters or a little less, as a build
/// writes it, its one list at version 1.
String _stored(int length) {
  const end = ']}]}';
  final into = _Into(length)
    ..add('{"manifest":$_manifest,"lists":[{"url":"$_list","etag":"\\"old\\"",')
    ..add('"plugins":[');
  _entries(into, 1, length - end.length);
  into.add(end);
  return utf8.decode(into.bytes);
}

const _wide = bool.fromEnvironment('WIDE');
const _kept = bool.fromEnvironment('KEPT');

/// The texts of an entry: its number stands between each two.
const _parts = [
  '{"packageName":"test.plugins.made.up.number',
  '","name":"Made Up Plugin ',
  '","version":',
  ',"url":"https://files.test/builds/number',
  '.sky","description":"Films and series of the made-up site number ',
  '","authors":["somebody","someone else"],"language":"en",'
      '"tvTypes":["Movie","TvSeries","Anime"],'
      '"iconUrl":"https://icons.test/number',
  '.png","status":1,"fileSize":2',
  ',"repositoryUrl":"https://lists.test/repo.json"}',
];

/// Entries at [version] until the next would pass [until].
void _entries(_Into into, int version, int until) {
  if (_wide) into.bytesOf(utf8.encode('{"name":"\u0915"},'));
  for (var i = 0; into.length + 600 < until; i++) {
    if (i > 0) into.add(',');
    for (var part = 0; part < _parts.length; part++) {
      into.add(_parts[part]);
      if (part == _parts.length - 1) break;
      into.number(part == 2 ? version : i);
    }
  }
}

Uint8List _bytes(String text) => Uint8List.fromList(text.codeUnits);

/// ASCII text written into one buffer made at its full size.
final class _Into {
  _Into(int capacity) : _buffer = Uint8List(capacity);

  final Uint8List _buffer;
  int length = 0;

  Uint8List get bytes => Uint8List.sublistView(_buffer, 0, length);

  void add(String text) {
    for (var i = 0; i < text.length; i++) {
      _buffer[length++] = text.codeUnitAt(i);
    }
  }

  void bytesOf(List<int> bytes) {
    for (final byte in bytes) {
      _buffer[length++] = byte;
    }
  }

  /// [value] in digits, five at the least, or one for less than ten.
  void number(int value) {
    for (var unit = value < 10 ? 1 : 10000; unit > 0; unit ~/= 10) {
      _buffer[length++] = 0x30 + value ~/ unit % 10;
    }
  }
}
