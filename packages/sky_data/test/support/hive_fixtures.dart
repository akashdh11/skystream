import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;
import 'package:sky_test/sky_test.dart' show hiveCrc32;

// Boxes the way v2 wrote them.
//
// The real Hive writes the good boxes, so a fixture is what v2's own code left
// on disk. The damage helpers (the frame walk and the frames' keys, garbling
// a frame, tearing a tail, a quarantined file, lock files, the checksum) work on bytes alone, so
// they live in `package:sky_test`, where the root's tests use them too. The
// frame encoder at the end builds frames by hand. It writes what the real Hive
// writes (the test of the encoder proves that against Hive itself, long keys
// included), and it also writes the one frame the real Hive refuses while
// asserts are on: a string key of more than 255 UTF-16 units, which a release
// build wrote.

/// A library row as v2's `addToLibrary` stored it (`storage_service.dart:149`).
Map<String, Object?> libraryRow(String url) => {
  'title': 'Title of $url',
  'url': url,
  'posterUrl': 'https://img.test/$url.jpg',
  'bannerUrl': null,
  'description': 'About $url',
  'type': 'movie',
  'provider': 'Provider',
};

/// A history row with the 21 fields v2's `saveProgress` wrote
/// (`storage_service.dart:516-540`).
Map<String, Object?> historyRow(int i) => {
  'title': 'Title $i',
  'url': 'https://site.test/title/$i',
  'posterUrl': 'https://img.test/$i.jpg',
  'bannerUrl': 'https://img.test/$i-banner.jpg',
  'description': 'A description of title $i that runs for a while.',
  'contentType': 'series',
  'provider': 'Provider',
  'tmdbId': 1000 + i,
  'imdbId': 'tt$i',
  'source': 'tmdb',
  'addonUrl': null,
  'addonType': null,
  'position': 1000 * i,
  'duration': 2400000,
  'lastStreamUrl': 'https://cdn.test/$i/index.m3u8',
  'lastEpisodeUrl': 'https://site.test/title/$i/e${i % 24}',
  'season': 1,
  'episode': i % 24,
  'episodeTitle': 'Episode ${i % 24}',
  'episodePosterUrl': 'https://img.test/$i-e.jpg',
  'timestamp': 1700000000000 + i,
};

/// Writes [entries] into the box [name] in [dir] with the real Hive 2.2.3, in
/// insertion order, and closes it again. A box that is already in [dir] gets
/// the entries appended as new frames, as a later run of v2 would have.
///
/// A key in [thenDelete] is deleted after the entries are written, so the file
/// ends with a delete frame for it. Hive writes no frame for a key the box does
/// not hold.
///
/// Hive closes the box by deleting its `.lock` file, so the directory holds
/// `<name>.hive` and nothing else of this box afterwards.
Future<void> writeHiveBox(
  Directory dir,
  String name,
  Map<String, Object?> entries, {
  Iterable<String> thenDelete = const [],
}) async {
  Hive.init(dir.path);
  try {
    final box = await Hive.openBox<dynamic>(name);
    await box.putAll(entries);
    if (thenDelete.isNotEmpty) await box.deleteAll(thenDelete);
  } finally {
    await Hive.close();
  }
}

/// The file Hive keeps box [name] in: `<name>.hive`.
File hiveFile(Directory dir, String name) =>
    File(p.join(dir.path, '$name.hive'));

/// The file an interrupted compaction leaves: `<name>.hivec`.
File hivecFile(Directory dir, String name) =>
    File(p.join(dir.path, '$name.hivec'));

/// Copies box [name]'s `.hive` file to `.hivec` and leaves the `.hive` where it
/// is. Delete the `.hive` for a box that only has the `.hivec`.
File copyToHivec(Directory dir, String name) =>
    hiveFile(dir, name).copySync(hivecFile(dir, name).path);

/// A frame that puts [value] under [key], byte for byte as Hive 2.2.3 writes it
/// without a cipher. [key] is an int or a String.
///
/// A string key's length takes one byte of the frame, whatever the key's UTF-8
/// length: Hive writes `bytes.length` as a byte, so it wraps at 256, and the
/// reader then takes the first bytes of the key for the whole of it. The only
/// guard Hive has is an assert on the key's UTF-16 length (`Frame.assertKey`,
/// at most 255). So a key of up to 255 UTF-16 units that takes more than 255
/// UTF-8 bytes (200 CJK characters, say) is written, wrapped and with a valid
/// checksum, by debug and release builds alike, and this encoder writes the
/// same bytes. A key of more than 255 UTF-16 units is refused by the real Hive
/// while asserts are on and was written by release builds; only this encoder
/// can write it here.
///
/// [value] may be null, a bool, an int, a double, a String, a `List<String>`, a
/// list of anything else in this list, or a map of these. A list of ints,
/// doubles or bools, which Hive writes in a packed form of its own, is refused.
Uint8List encodeHivePut(Object key, Object? value) =>
    _encodeFrame(key, (out) => _writeValue(out, value));

/// A frame that puts the raw bytes [value] under [key]: the type id first, then
/// what Hive writes for that type. For the values [encodeHivePut] does not
/// build, such as a `HiveList`.
Uint8List encodeHiveRaw(Object key, List<int> value) =>
    _encodeFrame(key, (out) => out.bytes(value));

/// A frame that deletes [key]: the key and no value, as Hive writes it.
Uint8List encodeHiveDelete(Object key) => _encodeFrame(key, null);

Uint8List _encodeFrame(Object key, void Function(_Out out)? writeValue) {
  final body = _Out();
  switch (key) {
    case int():
      body
        ..byte(0)
        ..uint32(key);
    case String():
      final text = utf8.encode(key);
      body
        ..byte(1)
        ..byte(text.length & 0xFF) // Hive: one byte, whatever the length
        ..bytes(text);
    default:
      throw ArgumentError.value(key, 'key', 'must be an int or a String');
  }
  writeValue?.call(body);
  final payload = body.take();
  final frame = _Out()
    ..uint32(4 + payload.length + 4)
    ..bytes(payload);
  final unsealed = frame.take();
  return (_Out()
        ..bytes(unsealed)
        ..uint32(hiveCrc32(unsealed)))
      .take();
}

void _writeValue(_Out out, Object? value) {
  switch (value) {
    case null:
      out.byte(0);
    case int():
      out
        ..byte(1)
        ..float64(value.toDouble());
    case double():
      out
        ..byte(2)
        ..float64(value);
    case bool():
      out
        ..byte(3)
        ..byte(value ? 1 : 0);
    case String():
      out.byte(4);
      _writeText(out, value);
    case List<int>() || List<double>() || List<bool>():
      throw ArgumentError.value(
        value,
        'value',
        'Hive packs this list in a form this encoder does not write',
      );
    case List<String>():
      out
        ..byte(9)
        ..uint32(value.length);
      for (final text in value) {
        _writeText(out, text);
      }
    case List():
      out
        ..byte(10)
        ..uint32(value.length);
      for (final item in value) {
        _writeValue(out, item);
      }
    case Map():
      out
        ..byte(11)
        ..uint32(value.length);
      for (final entry in value.entries) {
        _writeValue(out, entry.key);
        _writeValue(out, entry.value);
      }
    default:
      throw ArgumentError.value(value, 'value', 'is not a type v2 stored');
  }
}

void _writeText(_Out out, String text) {
  final bytes = utf8.encode(text);
  out
    ..uint32(bytes.length)
    ..bytes(bytes);
}

/// A little-endian byte sink.
class _Out {
  final BytesBuilder _builder = BytesBuilder();

  void byte(int value) => _builder.addByte(value);

  void bytes(List<int> values) => _builder.add(values);

  void uint32(int value) => _builder.add(
    Uint8List(4)..buffer.asByteData().setUint32(0, value, Endian.little),
  );

  void float64(double value) => _builder.add(
    Uint8List(8)..buffer.asByteData().setFloat64(0, value, Endian.little),
  );

  Uint8List take() => _builder.takeBytes();
}
