import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// The bytes of a Hive 2.2.3 box, and the damage a tester's device did to one.
//
// These work on a file's bytes alone, so this package needs no `hive`. The real
// Hive writes the boxes that a test damages, and a test reads the result back
// with whatever it is testing. A damage helper changes bytes of a file the way
// a failing disk or a killed process does, and leaves the rest of it alone.
//
// A frame is `[length][key][value][checksum]`. The length is a little-endian
// uint32 that counts itself and the checksum, and is at least 8. The key is a
// type byte (0 for an int, 1 for a string) followed by a uint32 for an int key,
// or by a length byte and the text for a string key. The checksum is the CRC-32
// of every byte before it. A delete frame has a key and no value.

/// Where a frame sits in a Hive file, and how many bytes it takes.
typedef HiveFrame = ({int offset, int length});

/// The frames of [bytes], found by walking the length fields as Hive does: each
/// frame starts with its length as a little-endian uint32 that counts the
/// field itself and the checksum at the end, and is at least 8. The walk stops
/// at a length that cannot be right or a frame that runs past the end.
///
/// Meant for a file the real Hive has just written, to find a frame to damage.
List<HiveFrame> hiveFrames(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final frames = <HiveFrame>[];
  var offset = 0;
  while (offset + 4 <= bytes.length) {
    final length = data.getUint32(offset, Endian.little);
    if (length < 8 || offset + length > bytes.length) break;
    frames.add((offset: offset, length: length));
    offset += length;
  }
  return frames;
}

/// How many bytes the key takes at the start of a frame's body: a type byte
/// and a uint32 for an int key, or a type byte, a length byte and the text for
/// a string key.
int _keyBytes(Uint8List bytes, int keyStart) =>
    bytes[keyStart] == 0 ? 5 : 2 + bytes[keyStart + 1];

/// The key of [frame], a frame of [file] found by [hiveFrames]: an [int] for an
/// int key, and for a string key its text, as many UTF-8 bytes as the frame's
/// length byte says. [file] may be a view of a larger buffer, as [hiveFrames]
/// takes one: offsets count from the start of the view.
///
/// Throws a [FormatException] for a string key that is not UTF-8, as a frame
/// damaged in its key is.
Object hiveFrameKey(Uint8List file, HiveFrame frame) {
  final keyStart = frame.offset + 4;
  if (file[keyStart] == 0) {
    return ByteData.sublistView(file).getUint32(keyStart + 1, Endian.little);
  }
  final length = file[keyStart + 1];
  return utf8.decode(
    Uint8List.sublistView(file, keyStart + 2, keyStart + 2 + length),
  );
}

/// Whether [frame] of [file] puts a value under its key. A frame that deletes
/// the key is the key alone: the real Hive writes at least a type byte for a
/// value, null included.
bool hiveFrameHasValue(Uint8List file, HiveFrame frame) =>
    frame.length > 4 + _keyBytes(file, frame.offset + 4) + 4;

/// Whether [frame] of [file] ends in the CRC-32 of the bytes before it, as a
/// frame that is whole does. A frame garbled in its key or value fails; a frame
/// whose length field was damaged is not found by [hiveFrames] at all.
bool hiveFrameIsIntact(Uint8List file, HiveFrame frame) =>
    hiveFrameHasValidChecksum(
      Uint8List.sublistView(file, frame.offset, frame.offset + frame.length),
    );

/// Flips every bit of [count] bytes at the start of the value of frame [index]
/// of [file]. The frame's length field and key stay as they were, so the frame
/// still has its length and fails its checksum only.
///
/// Throws an [ArgumentError] when the frame's value is shorter than [count].
void garbleFrameValue(File file, int index, {int count = 8}) {
  final bytes = file.readAsBytesSync();
  final frame = hiveFrames(bytes)[index];
  final valueStart = frame.offset + 4 + _keyBytes(bytes, frame.offset + 4);
  final valueEnd = frame.offset + frame.length - 4;
  if (valueEnd - valueStart < count) {
    throw ArgumentError.value(
      count,
      'count',
      'frame $index has a value of only ${valueEnd - valueStart} bytes',
    );
  }
  for (var i = valueStart; i < valueStart + count; i++) {
    bytes[i] ^= 0xFF;
  }
  file.writeAsBytesSync(bytes);
}

/// Overwrites the length field of frame [index] of [file] with [length], as a
/// damaged disk sector would. The rest of the file stays as it was.
void setFrameLength(File file, int index, int length) {
  final bytes = file.readAsBytesSync();
  final frame = hiveFrames(bytes)[index];
  ByteData.sublistView(bytes).setUint32(frame.offset, length, Endian.little);
  file.writeAsBytesSync(bytes);
}

/// Cuts the last [count] bytes off [file], as a process killed in the middle of
/// a write leaves it.
void truncateTail(File file, int count) {
  final bytes = file.readAsBytesSync();
  file.writeAsBytesSync(Uint8List.sublistView(bytes, 0, bytes.length - count));
}

/// Writes `<name>.hive.corrupt-<stamp>`, the name v2 gave a box it could not
/// open (`_quarantineBox`, `storage_service.dart:123-137`), and returns the
/// file. [stamp] is the milliseconds since the epoch of the quarantine.
File writeQuarantined(
  Directory dir,
  String name, {
  int stamp = 1700000000000,
  List<int> bytes = const [1, 2, 3],
}) =>
    File('${dir.path}${Platform.pathSeparator}$name.hive.corrupt-$stamp')
      ..writeAsBytesSync(bytes);

/// Puts an empty `<name>.lock` beside every `<name>.hive` and `<name>.hivec` in
/// [dir] that has none, as v2's directory has them: Hive locks a box while it
/// is open and deletes the lock when the box is closed, so the boxes of an app
/// that the system killed still have theirs.
///
/// A directory with these shows a read that opens a box through Hive's file
/// backend. That open creates the lock, truncates it, and deletes it again on
/// close, which leaves a directory with no lock exactly as it was, and does not
/// leave one with a lock.
void writeLockFiles(Directory dir) {
  for (final entity in dir.listSync()) {
    if (entity is! File) continue;
    final fileName = entity.uri.pathSegments.last;
    final String name;
    if (fileName.endsWith('.hivec')) {
      name = fileName.substring(0, fileName.length - '.hivec'.length);
    } else if (fileName.endsWith('.hive')) {
      name = fileName.substring(0, fileName.length - '.hive'.length);
    } else {
      continue;
    }
    final lock = File('${dir.path}${Platform.pathSeparator}$name.lock');
    if (!lock.existsSync()) lock.writeAsBytesSync(const []);
  }
}

/// The standard CRC-32 (IEEE 802.3: reflected, polynomial 0xEDB88320, initial
/// value and final xor 0xFFFFFFFF) of [bytes]. It ends every frame Hive 2.2.3
/// writes without a cipher.
int hiveCrc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc = _crcTable[(crc ^ byte) & 0xFF] ^ (crc >> 8);
  }
  return crc ^ 0xFFFFFFFF;
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var crc = n;
  for (var bit = 0; bit < 8; bit++) {
    crc = (crc & 1) != 0 ? 0xEDB88320 ^ (crc >> 1) : crc >> 1;
  }
  return crc;
});

/// Whether [frame], the bytes of one whole frame, ends in the CRC-32 of the
/// bytes before it, as every frame Hive writes does. For a frame of a file, use
/// [hiveFrameIsIntact].
bool hiveFrameHasValidChecksum(Uint8List frame) =>
    hiveCrc32(Uint8List.sublistView(frame, 0, frame.length - 4)) ==
    ByteData.sublistView(frame).getUint32(frame.length - 4, Endian.little);
