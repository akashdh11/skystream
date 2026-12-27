import 'dart:typed_data';

import '../hls/joiner.dart' show JoinedPlace;
import 'engine_disk.dart';

/// How long each part of an mp4 is in the file, and how long it plays: the file
/// `places` of a download, for the index in front of the film (plan 5D, R8).
///
/// It only grows, 16 bytes for each part. **The journal says how many count.** So
/// a part's place is safe ([sync]) before the journal names the part, and what
/// it doesn't name is cut off when the file is opened.
final class Places {
  Places._(this._file, this._count);

  /// Opens the file at [path] for a film that has [count] parts, or gives null
  /// when it knows of fewer.
  static Future<Places?> open(
    EngineDisk disk,
    String path, {
    required int count,
  }) async {
    final file = await disk.open(path, create: true);
    try {
      if (await file.length() < count * _size) {
        await file.close();
        return null;
      }
      await file.cutTo(count * _size);
    } on Object {
      await file.close();
      rethrow;
    }
    return Places._(file, count);
  }

  final DiskFile _file;

  /// How many are written.
  int _count;

  /// Those that aren't yet.
  final List<JoinedPlace> _loose = [];

  /// How many bytes one takes.
  static const int _size = 16;

  void add(JoinedPlace place) => _loose.add(place);

  /// Writes what is new, and makes it last.
  Future<void> sync() async {
    if (_loose.isEmpty) return;
    final bytes = Uint8List(_loose.length * _size);
    final data = ByteData.sublistView(bytes);
    for (final (k, (:length, :time, :isKey)) in _loose.indexed) {
      data
        ..setUint32(k * _size, length)
        ..setUint32(k * _size + 4, isKey ? 1 : 0)
        ..setUint64(k * _size + 8, time);
    }
    await _file.write(_count * _size, bytes);
    await _file.sync();
    _count += _loose.length;
    _loose.clear();
  }

  /// All of them, from the film's beginning on. They have to be synced.
  Future<List<JoinedPlace>> all() async {
    final bytes = await _file.read(0, _count * _size);
    if (bytes.length < _count * _size) {
      throw const DiskException(DiskTrouble.other);
    }
    final data = ByteData.sublistView(bytes);
    return [
      for (var at = 0; at < bytes.length; at += _size)
        (
          length: data.getUint32(at),
          time: data.getUint64(at + 8),
          isKey: data.getUint32(at + 4) == 1,
        ),
    ];
  }

  Future<void> close() => _file.close();
}
