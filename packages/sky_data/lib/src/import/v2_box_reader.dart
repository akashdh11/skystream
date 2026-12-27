import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:hive/hive.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The five Hive boxes v2 kept its data in (`storage_service.dart:58-61` and
/// `:496`), each named by its file.
enum V2Box {
  /// The bookmarked titles.
  library('library_box'),

  /// The settings, the search history and the sync outbox.
  settings('settings_box'),

  /// What the extensions stored through the JS bridge.
  extensionData('extension_data_box'),

  /// The downloads' metadata.
  downloads('download_metadata_box'),

  /// The watch history.
  history('history_box');

  const V2Box(this.fileName);

  /// The box's name, which Hive also made its file name: `<fileName>.hive`.
  final String fileName;
}

/// How reading one box went.
enum BoxReadOutcome {
  /// The directory holds neither `<box>.hive` nor `<box>.hivec`. v2 never wrote
  /// the box, which is not an error.
  missing,

  /// Hive opened the file as it is: every frame whole and checked.
  ok,

  /// Hive would not open the file as it is. The reader walked its frames, left
  /// out the bad ones and the bytes it could not make into a frame, and kept
  /// what the rest hold. The counts of the snapshot say how much was left out.
  ///
  /// What it kept is what the good frames say, which is not always what v2 held
  /// last. If the newest save of a key sits in a bad frame, an older save of the
  /// same key shows instead: a torn save gives back the previous position. If
  /// the frame that deleted an entry is bad, the entry is back. And a frame the
  /// walk never reached, because it follows a length that cannot be trusted, is
  /// not read at all.
  salvaged,

  /// The file is there and Hive would not open it, and not one of its frames
  /// could be kept. The entries are empty.
  unreadable,
}

/// What [V2BoxReader.read] found in one box.
@immutable
class V2BoxSnapshot {
  /// A snapshot of [box]. A box that is [BoxReadOutcome.missing] has no
  /// [sourcePath], no entries and no frames.
  const V2BoxSnapshot({
    required this.box,
    required this.outcome,
    this.sourcePath,
    this.entries = const <Object, Object?>{},
    this.goodFrames = 0,
    this.badFrames = 0,
    this.droppedBytes = 0,
    this.firstError,
  });

  /// The box that was read.
  final V2Box box;

  /// How the read went.
  final BoxReadOutcome outcome;

  /// The file that was read: `<box>.hive`, or `<box>.hivec` when that is all
  /// there is. Null for a missing box.
  final String? sourcePath;

  /// The box's entries, keyed as Hive keyed them (an `int` or a `String`) and
  /// in Hive's order: the int keys first, then the string keys sorted as
  /// `String.compareTo` sorts them.
  ///
  /// Every value is plain data: a `Map<String, Object?>`, a `List<Object?>`, or
  /// a `null`, `bool`, `int`, `double` or `String`. v2 stored nothing else.
  /// Hive's built-in `DateTime` and `BigInt`, which v2 never stored, read as
  /// null. A value that cannot be reduced to plain data at all, such as a
  /// `HiveList`, which needs the box it points into, makes its frame a bad one.
  final Map<Object, Object?> entries;

  /// How many frames of the file were whole and checked: every put and every
  /// delete that was read, including puts that a later frame overwrote. For an
  /// [BoxReadOutcome.ok] box that is every frame of the file.
  final int goodFrames;

  /// How many frames had a length that fitted in the file but would not read:
  /// a checksum that did not match, content that does not parse, or a value
  /// that cannot be reduced to plain data. They are left out. Always 0 for an
  /// [BoxReadOutcome.ok] box.
  final int badFrames;

  /// How many bytes at the end of the file are in no frame: a frame that runs
  /// past the end of the file, a length that cannot be one, or fewer than four
  /// bytes. Always 0 for an [BoxReadOutcome.ok] box.
  final int droppedBytes;

  /// The text of the first error met while reading the file, for whoever has to
  /// find out why a box did not read whole. Null for an [BoxReadOutcome.ok] or a
  /// [BoxReadOutcome.missing] box.
  ///
  /// For damage it is Hive's own complaint about the first frame it could not
  /// read: `HiveError: Wrong checksum in bytes...` for a checksum, a cut-off
  /// frame or a length that cannot be one; a `FormatException` or a
  /// `HiveError: Cannot read, unknown typeId...` for a whole, checked frame that
  /// misparses, as v2's long keys do. Anything else is not damage to the file:
  /// a value the reader cannot use, or a fault in the reader, either of which
  /// would otherwise pass for damage. It is the first error only; the counts say
  /// how many frames failed.
  final String? firstError;
}

/// Reads v2's Hive boxes without changing anything in their directory, off the
/// calling isolate, and gets what it can out of damaged files.
///
/// It is the importer's only way into a tester's real v2 data, and that data is
/// messy: a frame garbled by a failing disk, a tail torn by a killed process,
/// a `.hivec` left by an interrupted compaction, a key that v2's builds, debug
/// and release alike, wrote wrong.
///
/// **Read-only.** The reader only lists, checks and reads files. It does not
/// open a box through Hive's file backend, which would create the box's `.lock`
/// file, truncate the box at its first bad frame, rename a lone `.hivec` to
/// `.hive`, and delete a `.hivec` that sits next to a `.hive`. Each read takes
/// the file's bytes and hands them to Hive's in-memory backend, which touches
/// no file at all.
///
/// **Off the calling isolate.** The file is read and parsed in an isolate of its
/// own, and the entries come back already reduced to plain data, so that the
/// calling isolate does no per-row work. [V2BoxReader.readWith] maps them into
/// what the caller needs in that same isolate, so that the mapping is off the
/// calling isolate too.
///
/// **Salvage.** A box that Hive will not open whole is walked frame by frame.
/// A frame is a little-endian uint32 that counts itself and the checksum at the
/// end of the frame (so it is at least 8), the key, the value (none, for a
/// delete), and a CRC-32. The walk follows the length fields: a length below 8,
/// or one that runs past the end of the file, ends it, and the rest of the file
/// is dropped. Each frame it finds is offered to Hive alone; the frames that
/// open are joined, in file order, and opened as one box, so that Hive replays
/// the puts and the deletes as it would have. A frame that is bad but has a
/// length that fits costs only itself.
///
/// **No resynchronisation.** The walk does not look for another frame after a
/// length it cannot trust, so a damaged length field costs the rest of the
/// file, and `droppedBytes` says how much that was. v2's own Hive went no
/// further than that: it cut a box off at its first bad frame.
///
/// **What salvage can return.** It keeps the frames that read, so what it gives
/// back can differ from what v2 held last. A key whose newest save is in a bad
/// frame shows its previous value (a torn save gives back the earlier
/// position), and an entry whose delete frame is bad is back. The outcome and
/// the counts of a salvaged box are the warning.
class V2BoxReader {
  /// A reader of the boxes in [dir], v2's application support directory.
  V2BoxReader(Directory dir) : _dir = dir;

  final Directory _dir;

  /// The Hive files of v2's boxes are `<name>.hive` and `<name>.hivec`, and a
  /// box v2 could not open was moved to `<name>.hive.corrupt-<milliseconds>`.
  static final RegExp _quarantined = RegExp(
    '^(?:${V2Box.values.map((box) => RegExp.escape(box.fileName)).join('|')})'
    r'\.hive\.corrupt-[0-9]+$',
  );

  /// Reads [box].
  ///
  /// The file is `<box>.hive`, or `<box>.hivec` when only that is there. With
  /// both, the `.hive` is the box and the `.hivec` an interrupted compaction,
  /// as Hive itself decides. A `.hivec` is read where it is and never renamed.
  ///
  /// Data problems do not throw: a damaged file is [BoxReadOutcome.salvaged] or
  /// [BoxReadOutcome.unreadable]. A file system error, such as a file that may
  /// not be read, does throw. It says nothing about the data, so it must not
  /// read as a box that is lost. Nor must a folder that can't be listed read as
  /// one without the box: that throws as well (7A-R6).
  ///
  /// A failure of the isolate itself throws too, as the error it raised: an
  /// [IsolateSpawnException] when it cannot start, a [RemoteError] when it ends
  /// without an answer (the system killed it, say). Those say nothing about the
  /// data either.
  ///
  /// It is [readWith] with a mapping that keeps the snapshot as it is.
  Future<V2BoxSnapshot> read(V2Box box) => readWith(box, _itself);

  /// Reads [box] as [read] does, and returns what [map] makes of the snapshot.
  ///
  /// [map] runs in the isolate that parsed the file, so the calling isolate
  /// does none of the mapping's per-row work, and receives only what [map]
  /// returns: the entries never cross. [map] is sent to that isolate: make it a
  /// top-level or static function, or a closure that holds nothing that cannot
  /// be sent. What it returns is sent back, and must be sendable as well.
  ///
  /// A missing box has nothing to parse, and [map] gets its empty snapshot on
  /// the calling isolate.
  ///
  /// It throws what [read] throws. An error [map] throws reaches the caller
  /// too, as `Isolate.run` passes on an error of its computation.
  Future<R> readWith<R>(
    V2Box box,
    R Function(V2BoxSnapshot snapshot) map,
  ) async {
    final path = await _sourceOf(box);
    if (path == null) {
      return map(V2BoxSnapshot(box: box, outcome: BoxReadOutcome.missing));
    }
    return _readInIsolate(box, path, map);
  }

  /// Reads [file], one of [asidesOf] of [box], as [readWith] does the box itself.
  Future<R> readAsideWith<R>(
    V2Box box,
    String file,
    R Function(V2BoxSnapshot snapshot) map,
  ) => _readInIsolate(box, p.join(_dir.path, file), map);

  /// The names of the files that v2 moved [box] aside to, the newest first. Only
  /// a person who tries the import again has them read, and only where the box
  /// itself gives nothing (plan 7A, part B): what they hold is older than it.
  Future<List<String>> asidesOf(V2Box box) async {
    int movedAt(String name) =>
        int.tryParse(name.substring(name.lastIndexOf('-') + 1)) ?? 0;
    return [
      for (final name in await quarantinedFiles())
        if (name.startsWith('${box.fileName}.hive.corrupt-')) name,
    ]..sort((a, b) => movedAt(b).compareTo(movedAt(a)));
  }

  /// Whether any of the five boxes is in the directory, as `<box>.hive` or
  /// `<box>.hivec`, or as a file v2 moved aside ([quarantinedFiles]). A box
  /// with nothing in it counts: v2 was used, and an import of it is a short
  /// one. So does a box moved aside, which is never read: the import's report
  /// lists it, and an install that has nothing else still runs the import, so
  /// that the user hears of it.
  ///
  /// It fails when the directory is there and can't be listed: nobody can say
  /// then that v2 left nothing, and an import that is marked done for want of
  /// data never runs again (7A-R6).
  Future<bool> hasV2Data() async {
    // A box that opens by its name is there, whatever the list says.
    final files = [for (final box in V2Box.values) ..._filesOf(box)];
    for (final path in files) {
      if (await File(path).exists()) return true;
    }
    final names = files.map(p.basename).toSet();
    return (await _listed()).any((entity) {
      final name = p.basename(entity.path);
      return entity is! Directory &&
          (names.contains(name) || _quarantined.hasMatch(name));
    });
  }

  /// The names of the files in the directory that v2 moved aside because their
  /// box would not open, sorted: `<box>.hive.corrupt-<milliseconds>` for one of
  /// the five boxes. They are reported, and never moved or deleted; an import
  /// doesn't read them, but for [asidesOf].
  Future<List<String>> quarantinedFiles() async {
    return [
      for (final entity in await _listed())
        if (entity is File && _quarantined.hasMatch(p.basename(entity.path)))
          p.basename(entity.path),
    ]..sort();
  }

  /// What lies in the directory, and nothing when there is none.
  Future<List<FileSystemEntity>> _listed() async {
    try {
      return await _dir.list(followLinks: false).toList();
    } on PathNotFoundException {
      return const [];
    }
  }

  /// Deletes what v2 left of [boxes], with their locks and the files it had moved
  /// aside. Only a person who starts over asks for it, and only once the import
  /// is done. It tries each file, and fails with the first that didn't go.
  Future<void> delete(Set<V2Box> boxes) async {
    if (!await _dir.exists()) return;
    final names = RegExp(
      '^(?:${boxes.map((box) => box.fileName).join('|')})'
      r'\.(?:hive|hivec|lock|hive\.corrupt-[0-9]+)$',
    );
    FileSystemException? failure;
    for (final entity in await _dir.list(followLinks: false).toList()) {
      if (entity is! File || !names.hasMatch(p.basename(entity.path))) continue;
      try {
        await entity.delete();
      } on PathNotFoundException {
        // Gone all the same.
      } on FileSystemException catch (error) {
        failure ??= error;
      }
    }
    if (failure != null) throw failure;
  }

  /// Where [box] may lie: `<box>.hive` before `<box>.hivec`, the order in which
  /// Hive's own open prefers them.
  List<String> _filesOf(V2Box box) => [
    for (final extension in const ['hive', 'hivec'])
      p.join(_dir.path, '${box.fileName}.$extension'),
  ];

  /// The file that holds [box], or null.
  ///
  /// `exists` also says no when the system refuses to look, so the directory's
  /// own list has the last word. A file that it names is there, and reading it
  /// says what is wrong.
  Future<String?> _sourceOf(V2Box box) async {
    final paths = _filesOf(box);
    for (final path in paths) {
      if (await File(path).exists()) return path;
    }
    final names = {
      for (final entity in await _listed())
        if (entity is! Directory) p.basename(entity.path),
    };
    for (final path in paths) {
      if (names.contains(p.basename(path))) return path;
    }
    return null;
  }
}

/// What the isolate sends back. Only plain data crosses: an enum, ints and a
/// map of maps, lists and scalars.
typedef _Parsed = ({
  BoxReadOutcome outcome,
  Map<Object, Object?> entries,
  int goodFrames,
  int badFrames,
  int droppedBytes,
  String? firstError,
});

/// Where a frame starts in the file and how many bytes it takes.
typedef _Frame = ({int offset, int length});

/// The shortest frame Hive accepts: the length, the shortest key and the CRC
/// (`BinaryReaderImpl.readFrame`).
const int _minFrameLength = 8;

/// The mapping of [V2BoxReader.read].
V2BoxSnapshot _itself(V2BoxSnapshot snapshot) => snapshot;

/// Reads and parses the file at [path], which holds [box], in an isolate of
/// its own, and returns what [map] makes of the snapshot there. A top-level
/// function, so the closure holds [box], [path], [map] and the isolate's name,
/// and nothing else is sent with it.
Future<R> _readInIsolate<R>(
  V2Box box,
  String path,
  R Function(V2BoxSnapshot snapshot) map,
) {
  final boxName = 'v2import_${box.fileName}';
  return Isolate.run(() async {
    final parsed = await _parseFile(path, boxName);
    return map(
      V2BoxSnapshot(
        box: box,
        outcome: parsed.outcome,
        sourcePath: path,
        entries: parsed.entries,
        goodFrames: parsed.goodFrames,
        badFrames: parsed.badFrames,
        droppedBytes: parsed.droppedBytes,
        firstError: parsed.firstError,
      ),
    );
  }, debugName: boxName);
}

Future<_Parsed> _parseFile(String path, String boxName) async =>
    _parse(await File(path).readAsBytes(), boxName);

/// Opens [bytes] as the box [boxName]; when Hive will not, salvages them.
Future<_Parsed> _parse(Uint8List bytes, String boxName) async {
  final walk = _walkFrames(bytes);
  final whole = await _entriesOf(bytes, boxName);
  final wholeEntries = whole.value;
  if (wholeEntries != null) {
    return (
      outcome: BoxReadOutcome.ok,
      entries: wholeEntries,
      goodFrames: walk.frames.length,
      badFrames: 0,
      droppedBytes: 0,
      firstError: null,
    );
  }

  // Each frame the walk found is a box of its own: Hive keeps no state from one
  // frame to the next, so a frame that opens alone opens in any company, and a
  // delete frame that opens alone still deletes when the puts come before it.
  final good = BytesBuilder(copy: false);
  var goodFrames = 0;
  var badFrames = 0;
  for (var i = 0; i < walk.frames.length; i++) {
    final frame = walk.frames[i];
    final slice = Uint8List.sublistView(
      bytes,
      frame.offset,
      frame.offset + frame.length,
    );
    if ((await _entriesOf(slice, '${boxName}_frame_$i')).value != null) {
      good.add(slice);
      goodFrames++;
    } else {
      badFrames++;
    }
  }
  final droppedBytes = bytes.length - walk.end;

  // Nothing kept is nothing salvaged: an empty list of frames would open as an
  // empty box, and a lost box must not read as one that was recovered.
  final salvaged = goodFrames == 0
      ? null
      : (await _entriesOf(good.takeBytes(), '${boxName}_salvaged')).value;
  return (
    outcome: salvaged == null
        ? BoxReadOutcome.unreadable
        : BoxReadOutcome.salvaged,
    entries: salvaged ?? <Object, Object?>{},
    goodFrames: goodFrames,
    badFrames: badFrames,
    droppedBytes: droppedBytes,
    firstError: whole.error,
  );
}

/// The frames of [bytes] that fit in it, found by their length fields, and the
/// offset where the walk ended: the end of the file when every byte is in a
/// frame.
({List<_Frame> frames, int end}) _walkFrames(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final frames = <_Frame>[];
  var offset = 0;
  while (offset + 4 <= bytes.length) {
    final length = data.getUint32(offset, Endian.little);
    if (length < _minFrameLength || offset + length > bytes.length) break;
    frames.add((offset: offset, length: length));
    offset += length;
  }
  return (frames: frames, end: offset);
}

/// Opens [bytes] with Hive's in-memory backend as the box [name], and returns
/// its entries as plain data, or the error that stopped it.
///
/// Every call needs a [name] that no box open in this isolate has: Hive finds
/// an open box by its name, and would hand back the earlier box. The box is
/// closed before this returns.
Future<_Guarded<Map<Object, Object?>>> _entriesOf(
  Uint8List bytes,
  String name,
) => _guarded(() async {
  final box = await Hive.openBox<dynamic>(name, bytes: bytes);
  try {
    return {
      for (final entry in box.toMap().entries)
        entry.key as Object: _plain(entry.value),
    };
  } finally {
    await box.close();
  }
});

/// [value] as plain data: a map becomes a `Map<String, Object?>` (v2's maps
/// have string keys; any other key is made one), a list a `List<Object?>`, and
/// a null, bool, number or string is kept. A `DateTime` or a `BigInt`, which
/// Hive's own adapters read and v2 never stored, becomes null. A `HiveList` is
/// a list that cannot be read without the box it points into: it throws here,
/// and the frame that holds it is a bad one.
Object? _plain(Object? value) => switch (value) {
  null || bool() || num() || String() => value,
  Map() => <String, Object?>{
    for (final entry in value.entries) '${entry.key}': _plain(entry.value),
  },
  List() => <Object?>[for (final item in value) _plain(item)],
  _ => null,
};

/// What [_guarded] came to: what the body returned, or the text of the error
/// that stopped it. Exactly one of the two is set.
typedef _Guarded<T extends Object> = ({T? value, String? error});

/// Runs [body] and returns what it returns, or, when it fails in any way, the
/// text of the first error. That text is kept for [V2BoxSnapshot.firstError]:
/// failing is how a damaged frame is found, but it is also how a fault in the
/// reader would show, and the text tells them apart.
///
/// It runs [body] in a zone of its own for the sake of `Hive.openBox`. When a
/// box will not open, `openBox` throws the error to its caller and also
/// completes a future of its own with the same error, and nothing listens to
/// that future. The second copy is an uncaught error. In an isolate that
/// `Isolate.run` started, an uncaught error ends the whole computation, however
/// well the caller caught the first copy, so no salvage could ever run. The
/// zone takes the second copy.
Future<_Guarded<T>> _guarded<T extends Object>(Future<T> Function() body) {
  final done = Completer<_Guarded<T>>();
  unawaited(
    runZonedGuarded(
      () async {
        _Guarded<T> result;
        try {
          result = (value: await body(), error: null);
        } catch (error) {
          result = (value: null, error: '$error');
        }
        if (!done.isCompleted) done.complete(result);
      },
      (error, stack) {
        if (!done.isCompleted) done.complete((value: null, error: '$error'));
      },
    ),
  );
  return done.future;
}
