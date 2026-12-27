// How much memory the building of a CloudStream listing takes (plan 6C-1): one
// plugin list of 4 MiB fetched, over a stored listing of the same size.
//
// It is no test: its name keeps it out of a run of the folder, and it proves
// nothing in a process it shares, since `ProcessInfo.maxRss` only ever grows.
// Run it alone, in this package's folder:
//
//     flutter test --no-pub test/catalog/cloudstream_build_probe.dart
//
// `--dart-define=WIDE=true` puts one name in another script into the list, as
// many real ones have: a text that holds it takes two bytes a character.
// `--dart-define=KEPT=true` names a second list, of one plugin, that is kept,
// so the build also reads the stored listing; else it needs nothing of that.
// `--dart-define=BEFORE=true` measures the builder before plan 6C-1 instead
// (`cloudstream_build_reference.dart`), on a worker as it ran.
//
// A small build comes first, so what a first build loads is not counted. The
// texts are written byte by byte into one buffer each: strings made on the
// way would leave the heap grown, and the build would hide in that room.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/src/catalog/cloudstream_listing.dart';

import 'cloudstream_build_reference.dart';

const _url = 'https://lists.test/repo.json';
const _list = 'https://lists.test/plugins.json';
const _other = 'https://lists.test/more.json';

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
    expect(built.refusals, everyElement(isNull));
    String times(int bytes) =>
        '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MiB, '
        '${(bytes / body.length).toStringAsFixed(1)} times the list';
    // What this file is for.
    // ignore: avoid_print
    print(
      'the list ${body.length} B, ${built.entries.length} '
      'entries; stored ${stored.length}; built ${built.listing.length}\n'
      'peak over the peak before: ${times(after - before)}\n'
      'peak over what was held before: ${times(after - held)}\n'
      'took $took ms',
    );
  });
}

typedef _Built = ({
  String listing,
  List<Object> entries,
  List<String?> refusals,
  String? refusal,
});

/// The build measured.
Future<_Built> _build(Uint8List body, String stored) async {
  final lists = [
    CloudStreamListFetched(_list, body: body, etag: '"new"'),
    if (_kept) const CloudStreamListKept(_other),
  ];
  if (_before) return _builtBefore(stored, lists);
  final built = await buildCloudStreamListing(
    url: _url,
    name: 'Probe',
    description: 'A made-up repository',
    iconUrl: null,
    stored: () async => stored,
    lists: lists,
    counted: 0,
  );
  return (
    listing: built.listing,
    entries: built.entries,
    refusals: built.refusals,
    refusal: built.refusal,
  );
}

Future<_Built> _builtBefore(String stored, List<CloudStreamListAnswer> lists) =>
    Isolate.run(
      () => referenceCloudStreamListing(
        url: _url,
        name: 'Probe',
        description: 'A made-up repository',
        iconUrl: null,
        stored: stored,
        lists: lists,
      ),
    );

/// A plugin list of [length] bytes or a little less, as a real one looks:
/// v2's eleven fields, at [version].
Uint8List _pluginList(int length, int version) {
  final into = _Into(length)..add('[');
  _entries(into, version, length - 1, '}');
  into.add(']');
  return into.bytes;
}

/// A stored listing of [length] characters or a little less, as a build
/// writes it, its first list at version 1.
String _stored(int length) {
  const end = '],"listEtags":{"$_list":"\\"old\\"","$_other":"\\"kept\\""}}';
  final into = _Into(length)
    ..add('{"url":"$_url","name":"Probe","description":"A made-up repository",')
    ..add('"iconUrl":null,"plugins":[');
  _entries(into, 1, length - end.length - 600, ',"pluginList":"$_list"}');
  into.add(',');
  _entry(into, 1, 0, ',"pluginList":"$_other"}');
  into.add(end);
  return utf8.decode(into.bytes);
}

const _wide = bool.fromEnvironment('WIDE');
const _kept = bool.fromEnvironment('KEPT');
const _before = bool.fromEnvironment('BEFORE');

/// The texts of an entry: its number stands between each two.
const _parts = [
  '{"internalName":"MadeUpPluginNumber',
  '","name":"Made Up Plugin ',
  '","url":"https://files.test/builds/number',
  '.cs3","version":',
  ',"status":1,"authors":["somebody","someone else"],'
      '"description":"Films and series of the made-up site number ',
  '","tvTypes":["Movie","TvSeries","Anime"],"language":"en",'
      '"iconUrl":"https://icons.test/number',
  '.png","fileSize":2',
  '',
];

/// Entries at [version], each ended by [end], until the next would pass
/// [until].
void _entries(_Into into, int version, int until, String end) {
  if (_wide) into.bytesOf(utf8.encode('{"url":"","name":"\u0915"},'));
  for (var i = 0; into.length + 600 < until; i++) {
    if (i > 0) into.add(',');
    _entry(into, version, i, end);
  }
}

void _entry(_Into into, int version, int i, String end) {
  for (var part = 0; part < _parts.length - 1; part++) {
    into
      ..add(_parts[part])
      ..number(part == 3 ? version : i);
  }
  into.add(end);
}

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
